# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Subscriptions::OrganizationUpdates, type: :graphql do
  let(:agent)        { create(:agent) }
  let(:organization) { create(:organization) }
  let(:variables)    { { organizationId: gql.id(organization) } }
  let(:mock_channel) { build_mock_channel }
  let(:subscription) do
    <<~QUERY
      subscription organizationUpdates($organizationId: ID!, $initial: Boolean = false) {
        organizationUpdates(organizationId: $organizationId, initial: $initial) {
          organization {
            name
          }
        }
      }
    QUERY
  end

  before do
    gql.execute(subscription, variables: variables, context: { channel: mock_channel })
  end

  shared_examples 'subscribes and receives updates' do
    it 'subscribes' do
      expect(gql.result.data).to eq({ 'organization' => nil })
    end

    context 'with initial data' do
      let(:variables) { { organizationId: gql.id(organization), initial: true } }

      it 'subscribes with initial data' do
        expect(gql.result.data[:organization][:name]).to eq(organization.name)
      end
    end

    it 'receives organization updates' do
      organization.save!

      expect(mock_channel.mock_broadcasted_messages.first.dig(:result, 'data', 'organizationUpdates', 'organization', 'name')).to eq(organization.name)
    end
  end

  context 'with an agent', authenticated_as: :agent do
    context 'with permission' do
      include_examples 'subscribes and receives updates'

      context 'when losing permissions' do
        it 'receives no data anymore' do
          agent.update!(roles: [])
          organization.save!

          expect(mock_channel.mock_broadcasted_messages.first[:result]).to include(
            {
              'data'   => nil,
              'errors' => include(
                include(
                  'message' => 'Access forbidden by Gql::Types::OrganizationType',
                ),
              ),
            }
          )
        end
      end
    end

    it_behaves_like 'graphql responds with error if unauthenticated'
  end

  context 'with an admin of organizations', authenticated_as: :organization_admin do
    let(:organization_admin) { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }
    let(:role)               { create(:role, :customer) }
    let(:subscription) do
      <<~QUERY
        subscription organizationUpdates($organizationId: ID!) {
          organizationUpdates(organizationId: $organizationId) {
            organization {
              sharingMode
              sharingRoles {
                totalCount
                edges {
                  node {
                    name
                  }
                }
              }
            }
          }
        }
      QUERY
    end

    def broadcasted_organization
      mock_channel.mock_broadcasted_messages.last.dig(:result, 'data', 'organizationUpdates', 'organization')
    end

    it 'receives the mode and the selection' do
      organization.update!(sharing_mode: 'per_role', sharing_roles: [role])

      expect(broadcasted_organization).to eq('sharingMode' => 'per_role', 'sharingRoles' => { 'totalCount' => 1, 'edges' => [{ 'node' => { 'name' => role.name } }] })
    end

    context 'when only the selection changes' do
      let(:organization) { create(:organization, sharing_mode: 'per_role') }

      it 'receives the selection' do
        organization.sharing_roles << role

        expect(broadcasted_organization).to include('sharingRoles' => { 'totalCount' => 1, 'edges' => [{ 'node' => { 'name' => role.name } }] })
      end
    end
  end

  context 'with a customer', authenticated_as: :customer do
    let(:customer) { create(:customer, organization: organization) }

    include_examples 'subscribes and receives updates'

    context 'when losing permissions' do
      let(:customer) { create(:customer) }

      it 'raises an error' do
        expect(gql.result.error_type).to eq(Exceptions::Forbidden)
      end
    end
  end
end
