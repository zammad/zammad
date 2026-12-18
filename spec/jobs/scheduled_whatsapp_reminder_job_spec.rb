# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ScheduledWhatsappReminderJob, type: :job do
  let(:channel)       { create(:whatsapp_channel) }
  let(:ticket)        { create(:whatsapp_ticket, channel: channel) }
  let(:reminder_time) { 12.hours.from_now }
  let(:locale)        { Locale.default }

  describe '.perform' do
    subject(:job) { described_class.new(reminder_time, ticket, locale) }

    let(:article) { create(:whatsapp_article, ticket: ticket) }

    before do
      article
    end

    it 'adds a reminder article to the ticket' do
      expect(job.perform(ticket, locale)).to have_attributes(
        ticket_id:    ticket.id,
        type_id:      Ticket::Article::Type.lookup(name: 'whatsapp message').id,
        sender_id:    Ticket::Article::Sender.lookup(name: 'System').id,
        from:         "#{channel.options[:name]} (#{channel.options[:phone_number]})",
        to:           article.from,
        subject:      described_class::DEFAULT_REMINDER_MESSAGE.truncate(100, omission: '…'),
        internal:     false,
        body:         described_class::DEFAULT_REMINDER_MESSAGE,
        content_type: 'text/plain',
      )
    end

    context 'when the customer has no phone number' do
      let(:article) { create(:whatsapp_article, ticket: ticket, from_phone_number: nil, from_user_id: 'MY.644848465702660', from_name: 'Jane Doe') }

      it 'uses the BSUID in to' do
        expect(job.perform(ticket, locale)).to have_attributes(to: 'Jane Doe (MY.644848465702660)')
      end

      context 'with a username' do
        let(:article) { create(:whatsapp_article, ticket: ticket, from_phone_number: nil, from_user_id: 'MY.644848465702660', from_username: 'jane.doe', from_name: 'Jane Doe') }

        it 'uses the username in to' do
          expect(job.perform(ticket, locale)).to have_attributes(to: 'Jane Doe (jane.doe)')
        end
      end
    end

    context 'with locale other than default' do
      let(:locale) { 'de-de' }
      let(:source) { 'Hello, the customer service window for this conversation is about to expire, please reply to keep it open.' }
      let(:target) { "[translated] #{source}" }

      before do
        allow(Translation).to receive(:translate).with(locale, source).and_return(target)
      end

      it 'translates the reminder text' do
        expect(job.perform(ticket, locale)).to have_attributes(
          subject: target.truncate(100, omission: '…'),
          body:    target,
        )
      end
    end

    context 'when automatic reminders are turned off' do
      let(:channel) { create(:whatsapp_channel, reminder_active: false) }

      it 'skips the reminder article' do
        expect(job.perform(ticket, locale)).to be_falsey
      end
    end

    context 'with another channel' do
      let(:channel) { create(:facebook_channel) }

      it 'skips the reminder article' do
        expect(job.perform(ticket, locale)).to be_falsey
      end
    end

    context 'with closed ticket' do
      let(:ticket) { create(:whatsapp_ticket, channel: channel, state: Ticket::State.find_by(name: 'closed')) }

      it 'skips the reminder article' do
        expect(job.perform(ticket, locale)).to be_falsey
      end
    end

    context 'with customized reminder message' do
      let(:reminder_message) { Faker::Lorem.unique.sentence }
      let(:channel)          { create(:whatsapp_channel, reminder_message:) }

      it 'adds a reminder article to the ticket' do
        expect(job.perform(ticket, locale)).to have_attributes(
          ticket_id:    ticket.id,
          type_id:      Ticket::Article::Type.lookup(name: 'whatsapp message').id,
          sender_id:    Ticket::Article::Sender.lookup(name: 'System').id,
          from:         "#{channel.options[:name]} (#{channel.options[:phone_number]})",
          to:           article.from,
          subject:      reminder_message.truncate(100, omission: '…'),
          internal:     false,
          body:         reminder_message,
          content_type: 'text/plain',
        )
      end
    end
  end
end
