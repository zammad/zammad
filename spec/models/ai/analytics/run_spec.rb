# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AI::Analytics::Run, type: :model do
  subject(:ai_analytics_run) { create(:ai_analytics_run) }

  it { is_expected.to validate_presence_of(:identifier) }
  it { is_expected.to validate_presence_of(:ai_service_name) }
  it { is_expected.to belong_to(:locale).optional }
  it { is_expected.to belong_to(:related_object).optional }
  it { is_expected.to belong_to(:triggered_by).optional }
  it { is_expected.to belong_to(:regeneration_of).class_name('AI::Analytics::Run').optional }
  it { is_expected.to have_many(:regenerations).class_name('AI::Analytics::Run').with_foreign_key('regeneration_of_id').dependent(:nullify) }
  it { is_expected.to have_many(:usages).class_name('AI::Analytics::Usage').with_foreign_key('ai_analytics_run_id').dependent(:destroy) }
  it { is_expected.to have_many(:stored_results).class_name('AI::StoredResult').with_foreign_key('ai_analytics_run_id').dependent(:nullify) }

  describe '#history_ids' do
    it 'returns an empty list when the run wrote no history entries' do
      expect(ai_analytics_run.history_ids).to eq([])
    end

    context 'when history entries are set' do
      subject(:ai_analytics_run) { create(:ai_analytics_run, context: { 'metadata' => { 'model' => 'test' } }) }

      before { ai_analytics_run.update!(history_ids: [1, 2]) }

      it 'returns them and keeps the other context', :aggregate_failures do
        expect(ai_analytics_run.reload.history_ids).to eq([1, 2])
        expect(ai_analytics_run.context).to include('metadata' => { 'model' => 'test' })
      end
    end
  end

  describe '#stated_reason' do
    subject(:ai_analytics_run) { create(:ai_analytics_run, :stated_reason_requested, content:) }

    context 'when content has a reason' do
      let(:content) { { 'priority_id' => 3, 'reasoning' => 'The customer reports an outage.' } }

      it 'returns the reason' do
        expect(ai_analytics_run.stated_reason).to eq('The customer reports an outage.')
      end
    end

    context 'when content is a string' do
      let(:content) { 'plain text' }

      it 'returns nil' do
        expect(ai_analytics_run.stated_reason).to be_nil
      end
    end

    context 'when content has no reason' do
      let(:content) { { 'priority_id' => 3 } }

      it 'returns nil' do
        expect(ai_analytics_run.stated_reason).to be_nil
      end
    end

    context 'when the reason is blank' do
      let(:content) { { 'priority_id' => 3, 'reasoning' => ' ' } }

      it 'returns nil' do
        expect(ai_analytics_run.stated_reason).to be_nil
      end
    end

    context 'when the reason is not a string' do
      let(:content) { { 'reasoning' => true } }

      it 'returns nil' do
        expect(ai_analytics_run.stated_reason).to be_nil
      end
    end

    context 'when no reason was requested' do
      subject(:ai_analytics_run) { create(:ai_analytics_run, content: { 'reasoning' => 'BILLING' }) }

      it 'returns nil' do
        expect(ai_analytics_run.stated_reason).to be_nil
      end
    end
  end
end
