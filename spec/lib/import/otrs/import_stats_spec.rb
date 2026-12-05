# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Import::OTRS::ImportStats do
  let(:statistic) { { 'Queue' => 24, 'State' => states.count, 'Priority' => 5, 'User' => 8, 'CustomerUser' => 338, 'Ticket' => 603 } }

  def load_state_json(file)
    json_fixture("import/otrs/state/#{file}")
  end

  def stub_otrs_export(states)
    allow(Import::OTRS::Requester).to receive(:request_result).with(hash_including(Subaction: 'List')).and_return(statistic)
    allow(Import::OTRS::Requester).to receive(:request_result).with(hash_including(Subaction: 'Export', Object: 'State')).and_return(states)
  end

  around do |example|
    Import::OTRS::Requester.instance_variable_set(:@cache, nil)
    example.run
    Import::OTRS::Requester.instance_variable_set(:@cache, nil)
  end

  before do
    stub_otrs_export(states)
  end

  describe '#current_state' do
    context 'with a state of type removed' do
      let(:states) { %w[new open closed_successful removed].map { |state| load_state_json(state) } }

      it 'does not count it in the base total' do
        expect(described_class.current_state[:Base][:total]).to eq(24 + 3 + 5)
      end
    end

    context 'without a state of type removed' do
      let(:states) { %w[new open closed_successful].map { |state| load_state_json(state) } }

      it 'counts every state in the base total' do
        expect(described_class.current_state[:Base][:total]).to eq(24 + 3 + 5)
      end
    end

    context 'when the State export has no result' do
      let(:states) { %w[new open closed_successful removed].map { |state| load_state_json(state) } }

      before do
        stub_otrs_export(nil)
      end

      it 'counts every listed state in the base total' do
        expect(described_class.current_state[:Base][:total]).to eq(24 + 4 + 5)
      end
    end

    context 'when a state turns into removed before a retry in the same process' do
      let(:states)         { %w[new open closed_successful closed_unsuccessful].map { |state| load_state_json(state) } }
      let(:retried_states) { %w[new open closed_successful removed].map { |state| load_state_json(state) } }

      it 'takes the removed states from the statistic of the retry', :aggregate_failures do
        Import::OTRS::Requester.load('State')
        expect(described_class.current_state[:Base][:total]).to eq(24 + 4 + 5)

        Rails.cache.clear
        stub_otrs_export(retried_states)

        expect(described_class.current_state[:Base][:total]).to eq(24 + 3 + 5)
      end
    end
  end
end
