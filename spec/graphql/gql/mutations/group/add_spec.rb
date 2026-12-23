# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Validation and the saved attributes: spec/services/service/group/add_spec.rb
RSpec.describe Gql::Mutations::Group::Add, :aggregate_failures, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation groupAdd($input: GroupInput!) {
        groupAdd(input: $input) {
          group {
            name
          }
          errors {
            message
            field
          }
        }
      }
    QUERY
  end
  let(:input) { { nameLast: 'Support' } }

  before do
    gql.execute(query, variables: { input: })
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'returns the created group' do
      expect(gql.result.data[:group]).to eq('name' => 'Support')
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'raises an authorization error and creates no group' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
      expect(Group.exists?(name: 'Support')).to be(false)
    end
  end

  it_behaves_like 'graphql responds with error if unauthenticated'
end
