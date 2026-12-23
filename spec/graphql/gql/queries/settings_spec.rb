# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Which settings a user gets to see: spec/services/service/setting/list_spec.rb
RSpec.describe Gql::Queries::Settings, :aggregate_failures, type: :graphql do
  let(:query) do
    <<~QUERY
      query settings($area: String) {
        settings(area: $area) {
          name
          value
          attributes {
            name
          }
        }
      }
    QUERY
  end
  let(:variables) { { area: 'System::Branding' } }

  before do
    gql.execute(query, variables:)
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'returns the settings of the area' do
      expect(gql.result.data).to include(include('name' => 'product_name', 'value' => Setting.get('product_name')))
    end

    it 'returns a setting without a form the interface can render without attributes' do
      expect(gql.result.data).to include(include('name' => 'product_logo', 'attributes' => nil))
    end

    context 'with a sensitive value' do
      let(:variables) { { area: 'Spec::Area' } }

      before do
        create(:setting, name: 'spec_api_key', area: 'Spec::Area', state: 'SECRET-MARKER-4711',
                         options: { form: [{ display: '', null: false, name: 'spec_api_key', tag: 'input' }] })
        gql.execute(query, variables:)
      end

      it 'masks it' do
        expect(gql.result.data).to eq([{ 'name' => 'spec_api_key', 'value' => SensitiveParamsHelper::SENSITIVE_MASK, 'attributes' => [{ 'name' => 'spec_api_key' }] }])
      end
    end
  end

  context 'with a customer', authenticated_as: :customer do
    let(:customer) { create(:customer) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end

  it_behaves_like 'graphql responds with error if unauthenticated'
end
