# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::AI::Agent::Run::HistoryExecutions do
  subject(:service_result) { described_class.with_current_user(user).execute(object: ticket) }

  let(:group)    { create(:group) }
  let(:ticket)   { create(:ticket, group:) }
  let(:user)     { create(:agent, groups: [group]) }
  let(:ai_agent) { create(:ai_agent) }
  let(:content)  { { 'reasoning' => 'The customer asks for help as soon as possible.' } }
  let(:run)      { create(:ai_analytics_run, :stated_reason_requested, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, content:, context: { 'history_ids' => [11, 12] }) }

  before { run }

  it 'requires a current user' do
    expect { described_class.execute(object: ticket) }.to raise_error(%r{Current user is required})
  end

  it 'returns each run with the history entries it wrote and its reason' do
    expect(service_result).to eq([
                                   {
                                     run_id:                     run.id,
                                     history_ids:                [11, 12],
                                     stated_reason:              'The customer asks for help as soon as possible.',
                                     user_has_provided_feedback: false,
                                   },
                                 ])
  end

  context 'when the AI agent gave no reason' do
    let(:content) { { 'priority_id' => 3 } }

    it 'returns the run without a reason' do
      expect(service_result.first).to include(run_id: run.id, stated_reason: nil)
    end
  end

  context 'when the user rated the run' do
    before { create(:ai_analytics_usage, ai_analytics_run: run, user:, rating: false) }

    it 'tells that the user gave feedback' do
      expect(service_result.first).to include(user_has_provided_feedback: true)
    end
  end

  context 'when the user only opened the run' do
    before { create(:ai_analytics_usage, ai_analytics_run: run, user:, rating: nil) }

    it 'tells that the user gave no feedback' do
      expect(service_result.first).to include(user_has_provided_feedback: false)
    end
  end

  context 'when only another user rated the run' do
    before { create(:ai_analytics_usage, ai_analytics_run: run, user: create(:agent), rating: true) }

    it 'tells that the user gave no feedback' do
      expect(service_result.first).to include(user_has_provided_feedback: false)
    end
  end

  context 'when the user may not see the run' do
    let(:user)   { create(:agent_and_customer) }
    let(:ticket) { create(:ticket, group:, customer: user) }

    it 'leaves the run out' do
      expect(service_result).to be_empty
    end
  end

  context 'when the AI agent ran more than once' do
    let(:other_run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, context: { 'history_ids' => [13] }) }

    before { other_run }

    it 'returns each run once' do
      expect(service_result.pluck(:run_id)).to contain_exactly(run.id, other_run.id)
    end

    it 'tells for each run whether the user gave feedback' do
      create(:ai_analytics_usage, ai_analytics_run: other_run, user:, rating: true)

      expect(service_result.to_h { [it[:run_id], it[:user_has_provided_feedback]] }).to eq(run.id => false, other_run.id => true)
    end

    it 'loads the feedback of the user in one query' do
      usage_queries = 0

      count_usage_queries = lambda do |*, payload|
        usage_queries += 1 if payload[:sql].include?('FROM "ai_analytics_usages"')
      end

      ActiveSupport::Notifications.subscribed(count_usage_queries, 'sql.active_record') { service_result }

      expect(usage_queries).to eq(1)
    end
  end

  context 'when no AI agent changed the ticket' do
    let(:run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: create(:ticket), context: { 'history_ids' => [11] }) }

    it 'returns nothing' do
      expect(service_result).to be_empty
    end
  end
end
