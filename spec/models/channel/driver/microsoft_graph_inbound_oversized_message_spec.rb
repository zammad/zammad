# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Driver::MicrosoftGraphInbound, :aggregate_failures do
  describe '#fetch of an oversized message' do
    let(:channel)     { create(:email_channel) }
    let(:options)     { { user: 'support@example.com', password: 'token', keep_on_server: false } }
    let(:size)        { 1.megabyte }
    let(:graph)       { instance_double(MicrosoftGraph, list_messages: { items: [{ id: 'graph-id' }], total_count: 1 }, delete_message: nil) }
    let(:raw_message) { "From: Max Mustermann <max@example.com>\r\nSubject: Oversized\r\nMessage-ID: <oversized@example.com>\r\n\r\n#{'#' * 1000}" }

    before do
      create(:email_address, channel:)
      Setting.set('postmaster_max_size', 0.1)

      allow(MicrosoftGraph).to receive(:new).and_return(graph)
      allow(graph).to receive_messages(get_message_basic_details: { headers:, size: }, get_raw_message: raw_message)
      allow(channel).to receive(:deliver)
    end

    context 'when the message has internet message headers' do
      let(:headers) { { 'From' => 'Max Mustermann <max@example.com>', 'Subject' => 'Oversized', 'Message-ID' => '<oversized@example.com>' }.with_indifferent_access }

      it 'replies as postmaster from the headers and the size, without downloading the message' do
        described_class.new.fetch(options, channel)

        expect(graph).not_to have_received(:get_raw_message)
        expect(channel).to have_received(:deliver).with(include(to: 'max@example.com', References: '<oversized@example.com>', body: include('"Oversized"', '1.00 MB')))
        expect(graph).to have_received(:delete_message).with('graph-id')
      end
    end

    context 'when the message has no internet message headers' do
      let(:headers)        { {}.with_indifferent_access }
      let(:subject_header) { 'Oversized' }
      let(:from_address)   { 'max@example.com' }

      before do
        allow(graph).to receive(:get_message_sender_details).and_return({ from_name: 'Max Mustermann', from_address:, subject: subject_header, message_id: '<oversized@example.com>' })
      end

      it 'replies as postmaster from the sender details, without downloading the message' do
        described_class.new.fetch(options, channel)

        expect(graph).to have_received(:get_message_sender_details).with('graph-id')
        expect(graph).not_to have_received(:get_raw_message)
        expect(channel).to have_received(:deliver).with(include(to: 'max@example.com', References: '<oversized@example.com>', body: include('"Oversized"', '1.00 MB')))
      end

      context 'with a line break in the subject' do
        let(:subject_header) { "Oversized\r\nFrom: someone-else@example.com" }

        it 'replies to the sender' do
          described_class.new.fetch(options, channel)

          expect(channel).to have_received(:deliver).with(include(to: 'max@example.com'))
        end
      end

      context 'with a sender address that is no email address' do
        let(:from_address) { '/O=EXCHANGELABS/OU=EXCHANGE ADMINISTRATIVE GROUP (FYDIBOHF23SPDLT)/CN=RECIPIENTS/CN=MAX' }

        it 'removes the message without a reply' do
          expect { described_class.new.fetch(options, channel) }.not_to raise_error

          expect(channel).not_to have_received(:deliver)
          expect(graph).to have_received(:delete_message).with('graph-id')
        end
      end
    end

    context 'when the message store provides no message size' do
      let(:size)    { nil }
      let(:headers) { { 'From' => 'Max Mustermann <max@example.com>', 'Subject' => 'Oversized', 'Message-ID' => '<oversized@example.com>' }.with_indifferent_access }

      context 'with a downloaded message larger than allowed' do
        let(:raw_message) { "From: Max Mustermann <max@example.com>\r\nSubject: Oversized\r\nMessage-ID: <oversized@example.com>\r\n\r\n#{'#' * 200_000}" }

        it 'replies as postmaster instead of processing the message' do
          expect { described_class.new.fetch(options, channel) }.not_to change(Ticket, :count)

          expect(graph).to have_received(:get_raw_message).once
          expect(channel).to have_received(:deliver).with(include(to: 'max@example.com', References: '<oversized@example.com>'))
          expect(graph).to have_received(:delete_message).with('graph-id')
        end

        context 'without postmaster reply' do
          before { Setting.set('postmaster_send_reject_if_mail_too_large', false) }

          it 'ignores the message' do
            expect { described_class.new.fetch(options, channel) }
              .to raise_error(RuntimeError, %r{because message is too large})
              .and not_change(Ticket, :count)

            expect(channel).not_to have_received(:deliver)
            expect(graph).not_to have_received(:delete_message)
          end
        end
      end

      context 'with a downloaded message within the allowed size' do
        it 'processes the message downloaded once' do
          expect { described_class.new.fetch(options, channel) }.to change(Ticket, :count).by(1)

          expect(graph).to have_received(:get_raw_message).once
          expect(channel).not_to have_received(:deliver)
        end
      end
    end
  end
end
