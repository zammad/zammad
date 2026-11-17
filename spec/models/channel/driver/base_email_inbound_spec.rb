# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Driver::BaseEmailInbound, :aggregate_failures do
  describe '#fetch' do
    subject(:driver) { driver_class.new }

    let(:channel) { create(:email_channel) }

    # Stands in for the connection and the mailbox of a real driver, with the messages given as options.
    let(:driver_class) do
      Class.new(described_class) do
        def setup_connection(_options, check: false); end

        def messages_iterator(_keep_on_server, options)
          [options[:messages], options[:messages].size]
        end

        def fetch_single_message(msg, _count, _count_all)
          process(@channel, msg, false)

          Channel::Driver::BaseEmailInbound::MessageResult.new(success: true)
        end

        def fetch_wrap_up; end
      end
    end

    let(:good_mail) { "From: foo@example.com\nTo: support@example.com\nSubject: Good\n\nLorem ipsum dolor" }

    context 'when a message nests its parts deeper than a recursive walk can follow' do
      let(:poison_mail) { nested_multipart_mail(3_000, subject: 'Poison') }

      it 'saves it as a failed email and fetches the remaining messages' do
        result = nil

        expect { result = driver.fetch({ messages: [poison_mail, good_mail] }, channel) }
          .to change(FailedEmail, :count).by(1)
          .and change(Ticket, :count).by(1)

        expect(FailedEmail.last.data).to eq(poison_mail)
        expect(Ticket.last.title).to eq('Good')
        expect(result).to include(result: 'ok', fetched: 2)
      end
    end
  end
end
