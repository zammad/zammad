# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Import::OTRS::Async do
  describe '.start_bg' do
    let(:statistic) { { 'Queue' => 24, 'State' => 10, 'Priority' => 5, 'User' => 8, 'CustomerUser' => 338, 'Ticket' => 603 } }

    around do |example|
      Import::OTRS::Requester.instance_variable_set(:@cache, nil)
      example.run
      Import::OTRS::Requester.instance_variable_set(:@cache, nil)
    end

    before do
      Setting.set('import_mode', true)

      allow(Import::OTRS).to receive(:sleep)
      allow(Import::OTRS::Requester).to receive(:connection_test).and_return(true)
      allow(Import::OTRS).to receive(:start).and_return(true)
      allow(Import::OTRS::Requester).to receive(:request_result).with(hash_including(Subaction: 'List')).and_return(statistic)
      allow(Import::OTRS::Requester).to receive(:request_result).with(hash_including(Subaction: 'Export', Object: 'State')).and_return(nil)
    end

    context 'when the State export has no result' do
      it 'records the finished import', :aggregate_failures do
        Import::OTRS.start_bg

        expect(Rails.cache.read('import:state')).to include(result: 'import_done')
        expect(Setting.get('import_mode')).to be(false)
        expect(Setting.get('system_init_done')).to be(true)
      end
    end
  end
end
