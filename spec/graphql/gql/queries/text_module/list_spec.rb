# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Queries::TextModule::List, type: :graphql do
  let(:query) do
    <<~QUERY
      query textModuleList($search: String, $orderBy: String, $orderDirection: EnumOrderDirection) {
        textModuleList(search: $search, orderBy: $orderBy, orderDirection: $orderDirection) {
          totalCount
          edges {
            node {
              name
              groupIds
            }
          }
        }
      }
    QUERY
  end
  let(:variables) { {} }
  let(:group)     { create(:group) }

  let!(:text_modules) do
    [
      create(:text_module, name: 'Greeting', keywords: 'hello'),
      create(:text_module, name: 'Closing', keywords: 'bye', groups: [group]),
    ]
  end

  before do
    gql.execute(query, variables:)
  end

  def names
    gql.result.nodes.pluck('name')
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    it 'lists every text module, including the ones limited to groups the admin has no access to' do
      expect(names).to include(*text_modules.map(&:name))
    end

    context 'when searching' do
      let(:variables) { { search: 'bye' } }

      it 'matches the keywords' do
        expect(names).to eq(['Closing'])
      end
    end

    context 'when sorting descending by name' do
      let(:variables) { { orderBy: 'name', orderDirection: 'DESCENDING' } }

      it 'returns the reversed order' do
        expect(names).to eq(names.sort.reverse)
      end
    end
  end

  context 'with the groups of every text module', authenticated_as: :admin do
    let(:admin) { create(:admin) }
    let(:query) do
      <<~QUERY
        query textModuleList {
          textModuleList {
            edges {
              node {
                groupNames
              }
            }
          }
        }
      QUERY
    end

    def group_query_count
      count   = 0
      counter = ->(*, payload) { count += 1 if payload[:sql].match?(%r{FROM "groups(_text_modules)?"}) }

      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { gql.execute(query) }

      count
    end

    it 'loads the groups of a page with one query per table' do
      create_list(:text_module, 5, groups: create_list(:group, 2))

      expect(group_query_count).to eq(2)
    end
  end

  context 'with an admin who may manage text modules only', authenticated_as: :text_module_admin do
    let(:text_module_admin) { create(:user, roles: [create(:role, permission_names: %w[admin.text_module])]) }
    let(:group)             { create(:group, name: 'Secret') }
    let(:query) do
      <<~QUERY
        query textModuleList {
          textModuleList {
            edges {
              node {
                name
                groupNames
              }
            }
          }
        }
      QUERY
    end

    it 'names the groups the admin has no access to' do
      expect(gql.result.nodes).to include({ 'name' => 'Closing', 'groupNames' => ['Secret'] })
    end
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'raises an authorization error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end
end
