# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Search, sort and paging: spec/services/service/concerns/lists_records_spec.rb
RSpec.describe Gql::Queries::Group::List, type: :graphql do
  let(:query) do
    <<~QUERY
      query groupList {
        groupList {
          totalCount
          edges {
            node {
              name
            }
          }
        }
      }
    QUERY
  end

  let!(:group) { create(:group, name: 'Sales') }

  before do
    gql.execute(query)
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'lists the groups' do
      expect(gql.result.nodes.pluck('name')).to include(group.name)
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent, groups: [group]) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end

  it_behaves_like 'graphql responds with error if unauthenticated'
end
