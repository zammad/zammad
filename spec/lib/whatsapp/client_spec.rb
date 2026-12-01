# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Whatsapp::Client, :aggregate_failures do
  let(:access_token) { '1234' }

  describe '#new' do
    context 'with expected options' do
      it 'creates an instance' do
        expect(described_class.new(access_token:)).to be_a(described_class)
      end
    end

    context 'without expected options' do
      it 'raises an error' do
        expect { described_class.new(access_token: nil) }.to raise_error(ArgumentError, "The required parameter 'access_token' is missing.")
      end
    end
  end

  describe '#handle_error' do
    let(:client)    { described_class.new(access_token:) }
    let(:sdk_error) { WhatsappSdk::Api::Responses::HttpResponseError.new(http_status:, body:) }

    context 'with a Graph error object' do
      let(:http_status) { 400 }
      let(:body) do
        {
          'error' => {
            'message'    => '(#131026) Message undeliverable',
            'code'       => 131_026,
            'error_data' => { 'details' => 'Recipient is not a WhatsApp user' },
          },
        }
      end

      it 'raises a retryable error with the Graph message' do
        expect { client.handle_error(response: sdk_error) }.to raise_error(described_class::CloudAPIError, '(#131026) Message undeliverable: Recipient is not a WhatsApp user') do |e|
          expect(e).to be_retryable
        end
      end

      context 'with a code that is not recoverable' do
        let(:body) { { 'error' => { 'message' => 'Invalid parameter', 'code' => 100 } } }

        it 'raises a non-retryable error' do
          expect { client.handle_error(response: sdk_error) }.to raise_error(described_class::CloudAPIError, 'Invalid parameter') do |e|
            expect(e).not_to be_retryable
          end
        end
      end
    end

    context 'without a Graph error object' do
      let(:http_status) { 429 }

      shared_examples 'raising a retryable error with the HTTP status' do
        it 'raises a retryable error with the HTTP status' do
          expect { client.handle_error(response: sdk_error) }.to raise_error(described_class::CloudAPIError, 'The WhatsApp Cloud API responded with HTTP status 429.') do |e|
            expect(e).to be_retryable
          end
        end
      end

      context 'with an empty JSON object' do
        let(:body) { {} }

        it_behaves_like 'raising a retryable error with the HTTP status'
      end

      context 'with an empty body' do
        let(:body) { nil }

        it_behaves_like 'raising a retryable error with the HTTP status'
      end
    end
  end
end
