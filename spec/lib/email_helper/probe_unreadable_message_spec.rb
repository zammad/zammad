# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe EmailHelper::Probe, :aggregate_failures do
  let(:notice) { 'One of your incoming emails could not be imported (unknown token). Please remove it from your inbox directly.' }

  describe '.inbound' do
    subject(:probe_result) { described_class.inbound(adapter: 'imap', options: { host: 'mail.example.com', user: 'user@example.com', password: 'secret' }) }

    let(:driver) { Channel::Driver::Imap.new }

    before do
      allow(driver).to receive(:check_configuration).and_raise(error)
      allow(Channel::Driver::Imap).to receive(:new).and_return(driver)
    end

    context 'when the mailbox holds an unreadable email' do
      let(:error) { Channel::Driver::BaseEmailInbound::UnreadableMessageError.new(notice) }

      it 'marks the result' do
        expect(probe_result).to include(result: 'invalid', message: notice, unreadable_message: true)
      end
    end

    context 'when the server cannot be reached' do
      let(:error) { Errno::ECONNREFUSED.new }

      it 'does not mark the result' do
        expect(probe_result).to include(result: 'invalid')
        expect(probe_result).not_to have_key(:unreadable_message)
      end
    end
  end

  describe '.full' do
    subject(:probe_result) { described_class.full(email: 'user@example.com', password: 'secret') }

    let(:provider_server)     { { adapter: 'imap', options: { host: 'imap.example.com' } } }
    let(:guessed_server)      { { adapter: 'imap', options: { host: 'mail.example.com' } } }
    let(:failed_result)       { { result: 'invalid', message: 'Connection refused' } }
    let(:unreadable_result)   { { result: 'invalid', message: notice, message_human: nil, unreadable_message: true } }
    let(:provider_result)     { failed_result }
    let(:guess_results)       { [failed_result] }

    before do
      allow(EmailHelper).to receive_messages(
        mx_records:              [],
        provider:                { example: { domain: 'example.com', inbound: provider_server, outbound: provider_server } },
        provider_inbound_mx:     [],
        provider_outbound_mx:    [],
        provider_inbound_guess:  [guessed_server] * guess_results.size,
        provider_outbound_guess: [guessed_server],
      )
      allow(described_class).to receive(:inbound).with(provider_server).and_return(provider_result)
      allow(described_class).to receive(:inbound).with(guessed_server).and_return(*guess_results)
      allow(described_class).to receive(:outbound).and_return({ result: 'ok' })
    end

    context 'when no inbound server can be reached' do
      it 'returns the generic failure' do
        expect(probe_result).to eq(result: 'failed', reason: 'inbound failed')
      end
    end

    context 'when the provider settings reach a mailbox with an unreadable email' do
      let(:provider_result) { unreadable_result }

      it 'returns the notice to remove the email' do
        expect(probe_result).to include(result: 'failed', reason: 'inbound failed', message: notice, unreadable_message: true)
      end
    end

    context 'when guessed settings reach a mailbox with an unreadable email' do
      let(:guess_results) { [unreadable_result, failed_result] }

      it 'returns the notice to remove the email' do
        expect(probe_result).to include(result: 'failed', reason: 'inbound failed', message: notice, unreadable_message: true)
      end
    end

    context 'when other guessed settings succeed after an unreadable email' do
      let(:guess_results) { [unreadable_result, { result: 'ok', content_messages: 0 }] }

      it 'returns the detected settings' do
        expect(probe_result).to include(result: 'ok', setting: { inbound: guessed_server, outbound: guessed_server })
        expect(probe_result).not_to have_key(:message)
      end
    end
  end
end
