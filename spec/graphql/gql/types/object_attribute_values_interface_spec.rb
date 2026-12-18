# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Types::ObjectAttributeValuesInterface, db_strategy: :reset, type: :graphql do
  let(:group)    { create(:group) }
  let(:agent)    { create(:agent, groups: [group]) }
  let(:overview) { Overview.find_by(link: 'all_unassigned') }
  let(:query) do
    <<~QUERY
      query ticketsByOverview($overviewId: ID!) {
        ticketsByOverview(overviewId: $overviewId, first: 10) {
          edges {
            node {
              number
              objectAttributeValues {
                attribute {
                  name
                }
                value
              }
            }
          }
        }
      }
    QUERY
  end

  before do
    create(:object_manager_attribute_text, name: 'custom_value')
    create(:object_manager_attribute_text, name: 'internal_value', internal: true)
    ObjectManager::Attribute.migration_execute

    create_list(:ticket, 3, group:, custom_value: 'custom', internal_value: 'internal')
  end

  def object_attribute_list_loads(&)
    count    = 0
    callback = ->(*, payload) { count += 1 if payload[:sql].include?('"object_manager_attributes"."active"') }

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record', &)

    count
  end

  context 'with an agent', authenticated_as: :agent do
    it 'returns the non-internal values and loads the attributes once per query', :aggregate_failures do
      expect(object_attribute_list_loads { gql.execute(query, variables: { overviewId: gql.id(overview) }) }).to eq(1)

      expect(gql.result.nodes.length).to eq(3)
      expect(gql.result.nodes.pluck('objectAttributeValues')).to all(eq([{ 'attribute' => { 'name' => 'custom_value' }, 'value' => 'custom' }]))
    end
  end
end
