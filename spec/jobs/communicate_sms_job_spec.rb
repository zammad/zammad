# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CommunicateSmsJob, type: :job do
  describe 'failed delivery', :aggregate_failures do
    let(:channel)        { create(:sms_message_bird_channel) }
    let(:ticket)         { create(:ticket, preferences: { channel_id: channel.id }) }
    let(:article)        { create(:ticket_article, ticket:, type_name: 'sms', sender_name: 'Agent', to: '+491710000000') }
    let(:delivery_error) { 'Sms::MessageBird: Request not allowed (incorrect access_key) (error code: 2, parameter: access_key) (MessageBird::ErrorException)' }

    before do
      stub_request(:post, 'https://rest.messagebird.com/messages')
        .to_return(status: 401, body: '{"errors":[{"code":2,"description":"Request not allowed (incorrect access_key)","parameter":"access_key"}]}')

      article
      clear_jobs
      described_class.perform_later(article.id)
    end

    it 'adds an internal note after the last attempt' do
      3.times do
        perform_enqueued_jobs
        expect(ticket.reload.articles.count).to eq(1)
      end

      expect { perform_enqueued_jobs }.to raise_error(RuntimeError, delivery_error)

      expect(article.reload.preferences).to include(delivery_retry: 4, delivery_status: 'fail', delivery_status_message: delivery_error)
      expect(ticket.reload.articles.count).to eq(2)
      expect(ticket.articles.last).to have_attributes(
        body:        "Unable to send SMS message: #{delivery_error}",
        internal:    true,
        sender:      Ticket::Article::Sender.lookup(name: 'System'),
        type:        Ticket::Article::Type.lookup(name: 'note'),
        preferences: include(delivery_message: true, delivery_article_id_related: article.id),
      )
    end
  end
end
