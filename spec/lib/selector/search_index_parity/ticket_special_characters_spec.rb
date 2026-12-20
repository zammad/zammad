# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Selector SQL and search index parity', 'ticket special characters', searchindex: true do # rubocop:disable RSpec/DescribeClass
  let(:agent) { create(:agent, groups: [Group.first]) }

  let(:titles) do
    [
      'Part K*7 ready',
      'Part KAB7 ready',
      'Part KZ7 ready',
      'Path c:\temp\logs found',
      'Path c:/temp/logs found',
      'Code 100? open',
      'Code 1005 open',
      'Code 100x open',
    ]
  end

  before do
    Ticket.destroy_all
    titles.each { |title| create(:ticket, title: title, group: Group.first) }
    searchindex_model_reload([Ticket])
  end

  def found_titles(condition)
    sql_titles = Ticket.selectors(condition, { current_user: agent }).last.map(&:title)

    ids = SearchIndexBackend.selectors('Ticket', condition, { current_user: agent })[:object_ids]

    [sql_titles, Ticket.where(id: ids).pluck(:title)]
  end

  describe 'special characters in title conditions' do
    {
      'contains'           => [['K*7',      ['Part K*7 ready']],
                               ['c:\temp\logs', ['Path c:\temp\logs found']],
                               ['100?',     ['Code 100? open']]],
      'starts with one of' => [['Part K*7', ['Part K*7 ready']],
                               ['Path c:\temp', ['Path c:\temp\logs found']],
                               ['Code 100?', ['Code 100? open']]],
      'ends with one of'   => [['K*7 ready', ['Part K*7 ready']],
                               ['\logs found', ['Path c:\temp\logs found']],
                               ['100? open', ['Code 100? open']]],
    }.each do |operator, examples|
      examples.each do |value, expected|
        it "finds the same tickets for #{operator} #{value.inspect}" do
          condition = { 'ticket.title' => { operator: operator, value: operator.end_with?('one of') ? [value] : value } }

          sql_titles, es_titles = found_titles(condition)

          expect([sql_titles, es_titles]).to eq([expected, expected])
        end
      end
    end

    it 'finds the same tickets for contains not' do
      condition = { 'ticket.title' => { operator: 'contains not', value: 'K*7' } }

      sql_titles, es_titles = found_titles(condition)

      expect(es_titles).to match_array(sql_titles).and(match_array(titles - ['Part K*7 ready']))
    end

    it 'still treats * as a wildcard for matches' do
      condition = { 'ticket.title' => { operator: 'matches', value: 'Part KZ*' } }

      sql_titles, es_titles = found_titles(condition)

      expect([sql_titles, es_titles]).to eq([['Part KZ7 ready']] * 2)
    end

    it 'takes a backslash literally for matches with a wildcard' do
      condition = { 'ticket.title' => { operator: 'matches', value: 'Path c:\\temp*' } }

      sql_titles, es_titles = found_titles(condition)

      expect([sql_titles, es_titles]).to eq([['Path c:\\temp\\logs found']] * 2)
    end
  end
end
