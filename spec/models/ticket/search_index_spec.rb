# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Ticket::SearchIndex do
  def queries(table, &)
    count    = 0
    callback = lambda do |*, payload|
      count += 1 if payload[:sql].include?("FROM \"#{table}\"") && !payload[:cached]
    end

    ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record', &)
    end

    count
  end

  def create_article_with_attachments(ticket, *filenames)
    create(:ticket_article, ticket:).tap do |article|
      filenames.each { |filename| create(:store, object: 'Ticket::Article', o_id: article.id, filename:, data: "content of #{filename}") }
    end
  end

  describe '#search_index_attribute_lookup' do
    let(:ticket) { create(:ticket) }

    before do
      create_article_with_attachments(ticket, 'b.txt', 'a.txt')
      create_article_with_attachments(ticket)
      create_article_with_attachments(ticket, 'c.txt')
    end

    it 'adds the attachments to their articles in order of creation' do
      names = ticket.search_index_attribute_lookup['article'].map { |article| article['attachment'].pluck('_name') }

      expect(names).to eq([%w[b.txt a.txt], [], %w[c.txt]])
    end

    it 'looks up the attachments of all articles with one query', :aggregate_failures do
      expect(queries('stores') { ticket.search_index_attribute_lookup }).to eq(1)
      expect(queries('store_files') { ticket.search_index_attribute_lookup }).to eq(1)
    end

    it 'does not look up referenced records again for the next ticket', :aggregate_failures do
      other_ticket = Ticket.find(create(:ticket, group: ticket.group, customer: ticket.customer).id)
      Ticket.find(ticket.id).search_index_attribute_lookup

      %w[groups ticket_states ticket_priorities users].each do |table|
        expect(queries(table) { other_ticket.search_index_attribute_lookup }).to eq(0), table
      end
    end

    it 'contains the new data of a changed referenced record' do
      ticket.search_index_attribute_lookup
      Group.find(ticket.group_id).update!(name: 'Renamed group')

      expect(Ticket.find(ticket.id).search_index_attribute_lookup['group']).to include('name' => 'Renamed group')
    end
  end
end
