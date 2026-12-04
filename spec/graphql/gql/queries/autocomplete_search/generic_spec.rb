# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Queries::AutocompleteSearch::Generic, authenticated_as: :agent, type: :graphql do

  context 'when searching for users' do
    let(:agent)         { create(:agent, groups: [ticket.group]) }
    let!(:users)        { create_list(:customer, 3, lastname: 'AutocompleteSearch') }
    let!(:organization) { create(:organization, name: 'AutocompleteSearch') }
    let!(:ticket) do
      create(:ticket, title: 'AutocompleteSearch').tap do |ticket|
        # Article required to find ticket via SQL
        create(:ticket_article, ticket: ticket)
      end
    end

    let(:query) do
      <<~QUERY
        query autocompleteSearchGeneric($input: AutocompleteSearchGenericInput!)  {
          autocompleteSearchGeneric(input: $input) {
            value
            label
            object {
              ... on User { id }
              ... on Organization { id }
              ... on Ticket { id }
            }
          }
        }
      QUERY
    end
    let(:variables)    { { input: { query: query_string, limit:, onlyIn: only_in } } }
    let(:query_string) { 'AutocompleteSearch' }
    let(:limit)        { nil }
    let(:only_in)      { nil }

    before do
      gql.execute(query, variables: variables)
    end

    context 'without limit' do
      it 'finds all objects' do
        expect(gql.result.data.length).to eq(5)
      end
    end

    context 'with limit' do
      let(:limit) { 1 }
      let(:expected_data) do
        [
          {
            'label'  => "##{ticket.number} - #{ticket.title}",
            'value'  => ticket.id,
            'object' => { 'id' => gql.id(ticket) }
          },
          {
            'label'  => users.last.fullname,
            'value'  => users.last.id,
            'object' => { 'id' => gql.id(users.last) }
          },
          {
            'label'  => organization.name,
            'value'  => organization.id,
            'object' => { 'id' => gql.id(organization) }
          },
        ]
      end

      it 'respects the limit' do
        expect(gql.result.data).to eq(expected_data)
      end

      context 'with onlyIn' do
        let(:only_in) { ['Ticket'] }
        let(:expected_data) do
          [
            {
              'label'  => "##{ticket.number} - #{ticket.title}",
              'value'  => ticket.id,
              'object' => { 'id' => gql.id(ticket) }
            },
          ]
        end

        it 'filters objects' do
          expect(gql.result.data).to eq(expected_data)
        end
      end

      # An omitted 'onlyIn' searches the supported models, an explicitly empty
      #   one searches nothing.
      context 'with an empty onlyIn' do
        let(:only_in) { [] }

        it 'returns nothing' do
          expect(gql.result.data.length).to eq(0)
        end
      end
    end

    context 'when sending an empty search string' do
      let(:query_string) { '   ' }

      it 'returns nothing' do
        expect(gql.result.data.length).to eq(0)
      end
    end

    context 'when searching for organizations as customer without organization', authenticated_as: :customer do
      let(:customer) { create(:customer) }
      let(:only_in)  { ['Organization'] }

      it 'returns nothing' do
        expect(gql.result.data).to be_empty
      end
    end

    it_behaves_like 'graphql responds with error if unauthenticated'
  end

  context 'when searching for customers' do
    let(:agent)                  { create(:agent) }
    let(:organization)           { create(:organization, name: 'CustomerSearch') }
    let(:secondary_organization) { create(:organization) }

    let(:query) do
      <<~QUERY
        query autocompleteSearchGeneric($input: AutocompleteSearchGenericInput!) {
          autocompleteSearchGeneric(input: $input) {
            heading
            object {
              ... on User {
                id
                hasSecondaryOrganizations
                organization { id }
              }
              ... on Organization {
                id
                allMembers(first: 10) {
                  edges {
                    node {
                      id
                      hasSecondaryOrganizations
                    }
                  }
                }
              }
            }
          }
        }
      QUERY
    end
    let(:variables) { { input: { query: 'CustomerSearch', onlyIn: %w[User Organization] } } }

    def create_customers(secondary:, plain:)
      [
        create_list(:customer, secondary, lastname: 'CustomerSearch', organization:, organizations: [secondary_organization]),
        create_list(:customer, plain, lastname: 'CustomerSearch', organization:),
      ]
    end

    def count_queries(&)
      count    = 0
      callback = ->(*, payload) { count += 1 if payload[:name] != 'SCHEMA' }

      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record', &)

      count
    end

    def secondary_organization_flags(users)
      users.to_h { |user| [user['id'], user['hasSecondaryOrganizations']] }
    end

    it 'tells which users and members have secondary organizations', :aggregate_failures do
      secondary, plain = create_customers(secondary: 1, plain: 1)
      gql.execute(query, variables:)

      objects  = gql.result.data.pluck('object')
      users    = objects.select { |object| object.key?('hasSecondaryOrganizations') }
      members  = objects.flat_map { |object| object.dig('allMembers', 'edges')&.pluck('node') || [] }
      expected = { gql.id(secondary.first) => true, gql.id(plain.first) => false }

      expect(secondary_organization_flags(users)).to eq(expected)
      expect(secondary_organization_flags(members)).to eq(expected)
    end

    it 'shows the organization of a user as heading' do
      create_customers(secondary: 0, plain: 1)
      gql.execute(query, variables:)

      expect(gql.result.data.pluck('heading')).to include(organization.name)
    end

    it 'does not query the database once per found user' do
      create_customers(secondary: 1, plain: 1)
      few = count_queries { gql.execute(query, variables:) }

      create_customers(secondary: 3, plain: 3)
      many = count_queries { gql.execute(query, variables:) }

      expect(many).to eq(few)
    end

    context 'with organizations' do
      let(:query) do
        <<~QUERY
          query autocompleteSearchGeneric($input: AutocompleteSearchGenericInput!) {
            autocompleteSearchGeneric(input: $input) {
              headingPlaceholder
              object {
                ... on Organization { id }
              }
            }
          }
        QUERY
      end
      let(:variables) { { input: { query: 'MemberCount', onlyIn: ['Organization'] } } }

      def create_organizations_with_member(count)
        Array.new(count) do
          create(:customer, organization: create(:organization, name: "MemberCount #{SecureRandom.hex(4)}"))
        end
      end

      def member_counts
        gql.execute(query, variables:)

        gql.result.data.to_h { |entry| [entry['object']['id'], entry['headingPlaceholder']] }
      end

      it 'counts the primary and secondary members of each organization' do
        first  = create(:organization, name: 'MemberCount First')
        second = create(:organization, name: 'MemberCount Second')
        empty  = create(:organization, name: 'MemberCount Empty')

        create_list(:customer, 2, organization: first)
        create(:customer, organization: second, organizations: [first])

        expect(member_counts).to eq(
          gql.id(first)  => ['3'],
          gql.id(second) => ['1'],
          gql.id(empty)  => ['0'],
        )
      end

      it 'does not query the database once per found organization' do
        create_organizations_with_member(2)
        few = count_queries { gql.execute(query, variables:) }

        create_organizations_with_member(4)
        many = count_queries { gql.execute(query, variables:) }

        expect(many).to eq(few)
      end
    end
  end
end
