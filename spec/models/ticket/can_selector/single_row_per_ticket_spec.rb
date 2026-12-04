# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Ticket::CanSelector::SingleRowPerTicket do
  let(:agent)    { create(:agent, groups: Group.all) }
  let(:customer) { create(:customer, vip: true) }
  let(:tickets)  { create_list(:ticket, 2, customer:, group: Group.first) }
  let(:options)  { { current_user: agent, access: 'read' } }
  let(:relation) { Ticket.raw_selectors(condition, options) }

  let(:count_sql) do
    queries  = []
    callback = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { relation.count_rows }

    queries.grep(%r{COUNT}).sole
  end

  before do
    tickets.each { |ticket| create_list(:ticket_article, 2, ticket:, from: 'sender@count.example') }
    create(:ticket, group: Group.first)
  end

  context 'with a condition on the ticket only' do
    let(:condition) { { 'ticket.customer_id' => { operator: 'is', value: customer.id } } }

    it 'counts the tickets without grouping them', :aggregate_failures do
      expect(relation.count_rows).to eq(2)
      expect(count_sql).not_to include('GROUP BY')
    end

    it 'counts the same tickets after the relation was limited further', :aggregate_failures do
      limited = relation.where(id: tickets.first.id)

      expect(limited.count_rows).to eq(1)
      expect(limited.count).to eq({ tickets.first.id => 1 })
    end

    context 'when sorted by a relation, which joins and selects for the order' do
      let(:options) { super().merge(order_by: [{ column: 'owner', direction: 'ASC' }], locale: 'en-us') }

      it 'counts the tickets without grouping them', :aggregate_failures do
        expect(relation.count_rows).to eq(2)
        expect(count_sql).not_to include('GROUP BY')
      end
    end

    context 'when grouped by the organization, which only some tickets have' do
      let(:options) do
        super().merge(order_by: [{ column: 'organization', direction: 'ASC' }, { column: 'owner', direction: 'ASC' }], locale: 'en-us')
      end

      before { tickets.first.update!(organization: create(:organization)) }

      it 'counts the tickets with and without one, without grouping them', :aggregate_failures do
        expect(relation.count_rows).to eq(2)
        expect(count_sql).not_to include('GROUP BY')
      end
    end
  end

  context 'with a condition that joins a single row per ticket' do
    let(:condition) { { 'customer.vip' => { operator: 'is', value: true } } }

    it 'counts the tickets without grouping them', :aggregate_failures do
      expect(relation.count_rows).to eq(2)
      expect(count_sql).not_to include('GROUP BY')
    end
  end

  context 'with a condition that joins several rows per ticket' do
    let(:condition) { { 'article.from' => { operator: 'contains', value: 'count.example' } } }

    it 'counts every ticket once and keeps the grouping', :aggregate_failures do
      expect(relation.count_rows).to eq(2)
      expect(count_sql).to include('GROUP BY')
    end
  end
end
