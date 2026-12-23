# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Queries::TextModule::Suggestions, authenticated_as: :agent, type: :graphql do

  context 'when searching for text modules' do
    let(:groups)       { create_list(:group, 2) }
    let(:agent)        { create(:agent, groups: groups) }
    let(:ticket)       { create(:ticket, group: groups.first) }
    let(:customer)     { create(:customer) }
    let(:group)        { groups.first }
    let(:organization) { create(:organization) }
    let(:user)         { create(:user) }
    let!(:text_modules) do
      create_list(:text_module, 4).each_with_index do |tm, i|
        tm.name = "TextModuleTest#{i}"
        tm.keywords = "KeywordTextModuleTest#{i}"
        tm.content = 't:#{ticket.customer.fullname}-c:#{customer.fullname}-u:#{user.fullname}-g:#{group.name}-o:#{organization.name}-m:#{missing.nonexisting}' # rubocop:disable Lint/InterpolationCheck
        tm.groups = if i <= 2
                      groups
                    elsif i == 3
                      create_list(:group, 1)
                    else
                      []
                    end
        tm.save!
      end
    end
    let(:query) do
      <<~QUERY
        query textModuleSuggestions($query: String!, $limit: Int, $ticketId: ID, $customerId: ID, $userId: ID, $groupId: ID, $organizationId: ID)  {
          textModuleSuggestions(query: $query, ticketId: $ticketId, limit: $limit) {
            name
            keywords
            content
            renderedContent(templateRenderContext: { ticketId: $ticketId, customerId: $customerId, userId: $userId, groupId: $groupId, organizationId: $organizationId })
          }
        }
      QUERY
    end
    let(:variables)    { { query: query_string, limit: limit, ticketId: gql.id(ticket), customerId: gql.id(customer), userId: gql.id(user), groupId: gql.id(group), organizationId: gql.id(organization) } }
    let(:query_string) { 'TextModuleTest' }
    let(:limit)        { nil }

    before do
      gql.execute(query, variables: variables)
    end

    context 'with a ticket' do
      it 'calls text modules scope wih read context' do
        expect_any_instance_of(TextModulePolicy::Scope)
          .to receive(:resolve)
          .with(context: :read)
          .and_call_original

        gql.execute(query, variables: variables)
      end
    end

    context 'without a ticket' do
      let(:variables) { { query: query_string, limit: limit, customerId: gql.id(customer), userId: gql.id(user), groupId: gql.id(group), organizationId: gql.id(organization) } }

      it 'calls text modules scope wih create context' do
        expect_any_instance_of(TextModulePolicy::Scope)
          .to receive(:resolve)
          .with(context: :create)
          .and_call_original

        gql.execute(query, variables: variables)
      end
    end

    context 'without limit' do

      it 'finds all text modules with permission' do
        expect(gql.result.data.length).to eq(3)
      end
    end

    context 'with limit' do
      let(:limit) { 1 }

      it 'respects the limit' do
        expect(gql.result.data.length).to eq(limit)
      end
    end

    context 'with exact search' do
      context 'with a ticket present' do
        let(:first_text_module_payload) do
          {
            'name'            => text_modules.first.name,
            'keywords'        => text_modules.first.keywords,
            'content'         => text_modules.first.content,
            'renderedContent' => "t:#{ticket.customer.fullname}-c:#{customer.fullname}-u:#{user.fullname}-g:#{group.name}-o:#{organization.name}-m:-",
          }
        end
        let(:query_string) { text_modules.first.name.upcase }

        it 'has data' do
          expect(gql.result.data).to eq([first_text_module_payload])
        end
      end

      context 'without a ticket, but with a customer present' do
        let(:variables) { { query: query_string, limit: limit, ticketId: nil, customerId: gql.id(customer), userId: gql.id(user), groupId: gql.id(group), organizationId: gql.id(organization) } }
        let(:first_text_module_payload) do
          {
            'name'            => text_modules.first.name,
            'keywords'        => text_modules.first.keywords,
            'content'         => text_modules.first.content,
            'renderedContent' => "t:#{customer.fullname}-c:#{customer.fullname}-u:#{user.fullname}-g:#{group.name}-o:#{organization.name}-m:-",
          }
        end
        let(:query_string) { text_modules.first.name }

        it 'has data' do
          expect(gql.result.data).to eq([first_text_module_payload])
        end
      end
    end

    # The chat composer knows no ticket, customer or group.
    context 'without any record to render with' do
      let(:variables)    { { query: query_string, limit: limit } }
      let(:query_string) { text_modules.first.name }

      it 'fills in the current user and leaves a dash for everything else' do
        expect(gql.result.data.first).to include('renderedContent' => "t:--c:--u:#{agent.fullname}-g:--o:--m:-")
      end
    end

    context 'when sending an empty search string' do
      let(:query_string) { '   ' }
      let(:limit)        { 3 }

      it 'still returns text modules' do
        expect(gql.result.data.length).to eq(3)
      end
    end

    it_behaves_like 'graphql responds with error if unauthenticated'
  end

  context 'when an agent asks for the group names' do
    let(:group) { create(:group) }
    let(:agent) { create(:agent, groups: [group]) }
    let(:query) do
      <<~QUERY
        query textModuleSuggestions($query: String!) {
          textModuleSuggestions(query: $query) {
            groupNames
          }
        }
      QUERY
    end

    before do
      create(:text_module, name: 'GroupProbe', keywords: 'GroupProbe', groups: [group, create(:group)])
      gql.execute(query, variables: { query: 'GroupProbe' })
    end

    it 'leaves them out' do
      expect(gql.result.data).to eq([{ 'groupNames' => nil }])
    end
  end

  context 'when a text module uses a setting that is not sent to the frontend' do
    let(:group) { create(:group) }
    let(:agent) { create(:agent, groups: [group]) }
    let(:query) do
      <<~QUERY
        query textModuleSuggestions($query: String!) {
          textModuleSuggestions(query: $query) {
            renderedContent(templateRenderContext: {})
          }
        }
      QUERY
    end

    before do
      create(:text_module, name: 'SettingProbe', keywords: 'SettingProbe', content: 'secret: #{config.application_secret}', groups: [group]) # rubocop:disable Lint/InterpolationCheck
      gql.execute(query, variables: { query: 'SettingProbe' })
    end

    it 'does not render the setting value', :aggregate_failures do
      rendered = gql.result.data.first['renderedContent']

      expect(rendered).to start_with('secret: ')
      expect(rendered).not_to include(Setting.get('application_secret'))
    end
  end
end
