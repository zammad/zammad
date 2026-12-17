# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::AI::Agent::Run::HistoryLookup do
  subject(:service_result) { described_class.execute(object: ticket) }

  let(:ticket)   { create(:ticket) }
  let(:ai_agent) { create(:ai_agent) }
  let(:run)      { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, context: { 'history_ids' => [11, 12] }) }

  before { run }

  it 'returns the run by the id of each history entry it wrote' do
    expect(service_result).to eq(11 => run, 12 => run)
  end

  it 'does not load the payload of the runs' do
    expect(service_result[11]).not_to have_attribute(:payload)
  end

  context 'when the AI agent ran more than once' do
    let(:other_run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, context: { 'history_ids' => [13] }) }

    before { other_run }

    it 'keeps the runs apart' do
      expect(service_result).to eq(11 => run, 12 => run, 13 => other_run)
    end
  end

  context 'when a run wrote no history entries' do
    let(:run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket) }

    it 'returns nothing' do
      expect(service_result).to be_empty
    end
  end

  context 'when a run belongs to another ticket' do
    let(:run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: create(:ticket), context: { 'history_ids' => [11] }) }

    it 'returns nothing' do
      expect(service_result).to be_empty
    end
  end

  context 'when a run belongs to another AI feature' do
    let(:run) { create(:ai_analytics_run, identifier: 'ticket_summarize', related_object: ticket, context: { 'history_ids' => [11] }) }

    it 'returns nothing' do
      expect(service_result).to be_empty
    end
  end
end
