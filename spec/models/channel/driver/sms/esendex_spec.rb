# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Driver::Sms::Esendex do
  let(:gateway)           { described_class::API_URL }
  let(:message_body)      { 'Test' }
  let(:receiver_number)   { '+37060010000' }
  let(:sender_number)     { '+491000000000' }
  let(:api_key)           { '00q1234123423r5rwefdfsfsfef' }
  let(:account_reference) { 'EXDE0000000' }
  let(:options) do
    {
      adapter:           'sms/esendex',
      api_key:           api_key,
      account_reference: account_reference,
      sender:            sender_number,
    }
  end
  let(:expected_payload) do
    {
      accountReference: account_reference,
      channel:          'SMS',
      from:             sender_number,
      body:             { text: message_body },
      recipients:       [{ msisdn: receiver_number }],
    }
  end
  let(:instance) { described_class.new }

  def deliver
    instance.deliver(options, { recipient: receiver_number, message: message_body })
  end

  context 'when gateway accepts the message' do
    before do
      stub_request(:post, gateway)
        .with(body: expected_payload.to_json, headers: { 'X-Api-Key' => api_key, 'Content-Type' => %r{application/json} })
        .to_return(status: 202, body: { data: { requestId: SecureRandom.uuid, messageIds: [SecureRandom.uuid] } }.to_json)
    end

    it 'passes' do
      expect(deliver).to be true
    end

    context 'without a sender' do
      let(:sender_number)    { '' }
      let(:expected_payload) { super().except(:from) }

      it 'passes' do
        expect(deliver).to be true
      end
    end

    context 'with options left over from a Massenversand channel' do
      let(:options) { super().merge(gateway: 'https://gate1.goyyamobile.com/sms/sendsms.asp') }

      it 'sends to the Esendex API' do
        expect(deliver).to be true
      end
    end
  end

  context 'when gateway rejects the message' do
    before do
      stub_request(:post, gateway).to_return(status: 401, body: body)
    end

    context 'with an error list' do
      let(:body) { { errors: [{ errorCode: 'unauthenticatedError', errorMessage: "Request for authenticated route '/v2/messages' was unauthenticated" }] }.to_json }

      it 'raises the error message without the API key', :aggregate_failures do
        expect { deliver }.to raise_error(RuntimeError) { |error|
          expect(error.message).to include('was unauthenticated')
          expect(error.message).not_to include(api_key)
        }
      end
    end

    context 'with a JSON body without an error list' do
      let(:body) { 'null' }

      it 'raises the HTTP error' do
        expect { deliver }.to raise_error(RuntimeError, %r{Client Error})
      end
    end

    context 'with an error message that is not valid UTF-8' do
      let(:body) { "{\"errors\":[{\"errorMessage\":\"broken \xFF\"}]}".b }

      it 'raises the HTTP error' do
        expect { deliver }.to raise_error(RuntimeError, %r{Client Error})
      end
    end

    context 'with an unparsable body' do
      let(:body) { 'nope' }

      it 'raises the HTTP error' do
        expect { deliver }.to raise_error(RuntimeError, %r{Client Error})
      end
    end
  end

  context 'when in developer mode' do
    before { Setting.set('developer_mode', true) }

    it 'does not call the gateway', :aggregate_failures do
      expect(deliver).to be true
      expect(a_request(:post, gateway)).not_to have_been_made
    end
  end
end
