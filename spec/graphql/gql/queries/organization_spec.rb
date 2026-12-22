# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Queries::Organization, type: :graphql do
  context 'when fetching organization' do
    let(:user)         { create(:agent) }
    let(:organization) do
      create(:organization, sharing_mode: 'per_member').tap do |organization|
        organization.update!(sharing_members: create_list(:customer, 2, organization:))
      end
    end
    let(:variables) { { organizationId: gql.id(organization) } }
    let(:query) do
      <<~QUERY
        query organization($organizationId: ID!) {
          organization(organizationId: $organizationId) {
            id
            name
            sharingMode
            sharingRoles {
              totalCount
              edges {
                node {
                  name
                }
              }
            }
            sharingMembers(first: 1) {
              totalCount
              edges {
                node {
                  id
                }
              }
            }
            domain
            domainAssignment
            active
            note
            ticketsCount {
              open
              closed
            }
          }
        }
      QUERY
    end

    before do
      gql.execute(query, variables: variables)
    end

    context 'with authenticated session', authenticated_as: :user do
      context 'when querying by Id' do
        it 'has data without the ticket sharing' do
          expect(gql.result.data).to include('name' => organization.name, 'sharingMode' => nil, 'sharingRoles' => nil, 'sharingMembers' => nil)
        end
      end

      context 'with an admin of organizations' do
        let(:user) { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }

        it 'has the mode and pages the selected members' do
          expect(gql.result.data).to include(
            'sharingMode'    => 'per_member',
            'sharingRoles'   => { 'totalCount' => 0, 'edges' => [] },
            'sharingMembers' => { 'totalCount' => 2, 'edges' => [{ 'node' => { 'id' => gql.id(organization.sharing_members.min_by { |member| [member.firstname, member.lastname, member.id] }) } }] },
          )
        end

        context 'with the mode per role' do
          let(:organization) do
            create(:organization, sharing_mode: 'per_role', sharing_roles: [create(:role, :customer, name: 'Sharing B'), create(:role, :customer, name: 'Sharing A')])
          end

          it 'has the number of selected roles and the roles by name' do
            expect(gql.result.data).to include('sharingRoles' => { 'totalCount' => 2, 'edges' => [{ 'node' => { 'name' => 'Sharing A' } }, { 'node' => { 'name' => 'Sharing B' } }] })
          end
        end
      end

      context 'without organization' do
        let(:organization) { create(:organization).tap(&:destroy) }

        it 'fetches no organization' do
          expect(gql.result.error_type).to eq(ActiveRecord::RecordNotFound)
        end
      end

      context 'without organization assignment - no permission' do
        let(:user) { create(:customer) }

        it 'returns an error' do
          expect(gql.result.error_type).to eq(Exceptions::Forbidden)
        end
      end

      context 'with organization assignment - permission' do
        let(:user) { create(:customer, organization: organization) }

        it 'returns a record, but only limited data', :aggregate_failures do
          expect(gql.result.data).to include('name' => organization.name, 'sharingMode' => nil, 'sharingRoles' => nil, 'sharingMembers' => nil)
        end

        context 'with assignment to another organization' do
          let(:user) { create(:customer, organization: create(:organization)) }

          it 'returns an error' do
            expect(gql.result.error_type).to eq(Exceptions::Forbidden)
          end
        end
      end
    end

    it_behaves_like 'graphql responds with error if unauthenticated'
  end
end
