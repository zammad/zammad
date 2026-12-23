# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The behavior is covered by spec/services/service/setting/update_spec.rb.
RSpec.describe Gql::Mutations::SettingUpdate, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation settingUpdate($name: String!, $value: JSON!) {
        settingUpdate(name: $name, value: $value) {
          setting {
            name
            value
          }
          errors {
            message
            field
          }
        }
      }
    QUERY
  end
  let(:variables) { { name: 'product_name', value: 'Updated Helpdesk' } }

  before do
    gql.execute(query, variables:)
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'returns the updated setting' do
      expect(gql.result.data[:setting]).to eq('name' => 'product_name', 'value' => 'Updated Helpdesk')
    end

    context 'with a value holding a sensitive part' do
      let(:variables) { { name: 'github_config', value: { endpoint: 'https://example.com/graphql', api_token: 'secret' } } }

      it 'returns the value with the sensitive part masked' do
        expect(gql.result.data[:setting]['value']).to eq('endpoint' => 'https://example.com/graphql', 'api_token' => SensitiveParamsHelper::SENSITIVE_MASK)
      end
    end

    context 'without a value' do
      let(:variables) { { name: 'product_name' } }

      it 'rejects the request' do
        expect(gql.result.error_message).to include('$value')
      end

      it 'leaves the setting alone' do
        expect(Setting.get('product_name')).to eq('Zammad Helpdesk')
      end
    end
  end

  context 'with an admin lacking the permission of the setting', authenticated_as: :user do
    let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.user'])]) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Pundit::NotAuthorizedError)
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end

  it_behaves_like 'graphql responds with error if unauthenticated'
end
