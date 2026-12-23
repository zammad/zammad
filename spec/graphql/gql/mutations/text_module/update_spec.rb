# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Mutations::TextModule::Update, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation textModuleUpdate($id: ID!, $input: TextModuleInput!) {
        textModuleUpdate(id: $id, input: $input) {
          textModule {
            name
            active
          }
          errors {
            message
            field
          }
        }
      }
    QUERY
  end
  let(:group)       { create(:group) }
  let(:text_module) { create(:text_module, groups: [group]) }
  let(:input)       { { name: 'Renamed', active: false, groupIds: [] } }

  before do
    gql.execute(query, variables: { id: gql.id(text_module), input: })
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'updates the text module and removes the group limitation' do
      expect(text_module.reload).to have_attributes(name: 'Renamed', active: false, group_ids: [])
    end

    context 'with an ID of another type than a group' do
      let(:input) { { groupIds: [gql.id(admin)] } }

      it 'keeps the group limitation', :aggregate_failures do
        expect(gql.result.error_message).to eq('The text module can only be limited to groups.')
        expect(text_module.reload.group_ids).to eq([group.id])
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
