# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Mutations::TextModule::Add, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation textModuleAdd($input: TextModuleInput!) {
        textModuleAdd(input: $input) {
          textModule {
            name
            content
            groupIds
          }
          errors {
            message
            field
          }
        }
      }
    QUERY
  end
  let(:group) { create(:group) }
  let(:input) { { name: 'Greeting', content: 'Hello there', groupIds: [gql.id(group)] } }

  before do
    gql.execute(query, variables: { input: })
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'creates the text module limited to the given groups' do
      expect(TextModule.find_by(name: 'Greeting')).to have_attributes(group_ids: [group.id])
    end

    context 'without content' do
      let(:input) { { name: 'Greeting' } }

      it 'returns a user error' do
        expect(gql.result.data[:errors].first).to include('field' => 'content')
      end
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end
end
