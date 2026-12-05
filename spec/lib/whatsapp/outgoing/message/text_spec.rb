# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Whatsapp::Outgoing::Message::Text do
  let(:instance) { described_class.new(**params) }

  let(:params) do
    {
      access_token:     Faker::Omniauth.unique.facebook[:credentials][:token],
      phone_number_id:  Faker::Number.unique.number(digits: 15),
      recipient_number: Faker::PhoneNumber.unique.cell_phone_in_e164,
    }
  end

  describe '.deliver' do
    let(:body) { 'foobar' }

    before do
      allow_any_instance_of(WhatsappSdk::Api::Messages).to receive(:send_text).and_return(internal_response)
    end

    context 'with successful response' do
      let(:message_id) { "wamid.#{Faker::Crypto.unique.sha1}==" }
      let(:response)   { { id: message_id } }

      let(:internal_response) do
        Struct.new(:messages).new([Struct.new(:id).new(message_id)])
      end

      it 'returns sent message id' do
        expect(instance.deliver(body:)).to eq(response)
      end

      context 'when checking the recipient' do
        let(:messages_api) { instance_double(WhatsappSdk::Api::Messages, send_text: internal_response) }

        before do
          allow(WhatsappSdk::Api::Messages).to receive(:new).and_return(messages_api)

          instance.deliver(body:)
        end

        it 'sends to the phone number' do
          expect(messages_api).to have_received(:send_text)
            .with(sender_id: params[:phone_number_id].to_i, recipient_number: params[:recipient_number].to_i, recipient: nil, message: body)
        end

        context 'with a BSUID recipient' do
          let(:bsuid)  { "MY.#{Faker::Number.unique.number(digits: 15)}" }
          let(:params) { super().except(:recipient_number).merge(recipient: bsuid) }

          it 'sends to the BSUID without a phone number' do
            expect(messages_api).to have_received(:send_text)
              .with(sender_id: params[:phone_number_id].to_i, recipient_number: nil, recipient: bsuid, message: body)
          end
        end
      end
    end

    context 'with unsuccessful response' do
      before do
        exception = WhatsappSdk::Api::Responses::HttpResponseError.new(
          body:        Struct.new(:error).new({ 'message' => 'error message' }),
          http_status: 500,
        )
        allow_any_instance_of(WhatsappSdk::Api::Messages).to receive(:send_text).and_raise(exception)
      end

      let(:internal_response) { nil }

      it 'raises an error' do
        expect { instance.deliver(body:) }.to raise_error(Whatsapp::Client::CloudAPIError, 'error message')
      end
    end
  end
end
