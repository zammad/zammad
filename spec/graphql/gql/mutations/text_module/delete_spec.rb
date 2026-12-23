# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Mutations::TextModule::Delete, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation textModuleDelete($id: ID!) {
        textModuleDelete(id: $id) {
          success
          errors {
            message
          }
        }
      }
    QUERY
  end
  let(:text_module) { create(:text_module) }

  before do
    gql.execute(query, variables: { id: gql.id(text_module) })
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'deletes the text module' do
      expect(TextModule.exists?(text_module.id)).to be(false)
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end
end
