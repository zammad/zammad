# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CommunicateTelegramJob, type: :job do
  context 'when the channel is disabled', :aggregate_failures do
    let(:channel) { create(:telegram_channel, active: false) }
    let(:ticket) do
      create(:ticket, preferences: {
               channel_id:   channel.id,
               channel_area: channel.area,
               telegram:     { bid: channel.options[:bot][:id], chat_id: 123_456 },
             })
    end
    let(:article) { create(:ticket_article, ticket:, type_name: 'telegram personal-message', sender_name: 'Agent') }
    let(:message) { "Channel.find(#{channel.id}) is not active!" }

    before { allow(Rails.logger).to receive(:error) }

    it 'does not send the message' do
      described_class.perform_now(article.id)

      expect(a_request(:any, %r{api\.telegram\.org})).not_to have_been_made
      expect(article.reload.preferences).to include(delivery_retry:          1,
                                                    delivery_status:         'fail',
                                                    delivery_status_message: message)
      expect(Rails.logger).to have_received(:error).with(message)
    end

    it 'adds an internal note after the last attempt', performs_jobs: true do
      article
      clear_jobs
      described_class.perform_later(article.id)

      3.times { perform_enqueued_jobs }
      expect(ticket.reload.articles.count).to eq(1)

      expect { perform_enqueued_jobs }.to raise_error(RuntimeError, message)

      expect(a_request(:any, %r{api\.telegram\.org})).not_to have_been_made
      expect(article.reload.preferences).to include(delivery_retry: 4, delivery_status: 'fail')
      expect(ticket.reload.articles.last).to have_attributes(
        body:        "Unable to send telegram message: #{message}",
        internal:    true,
        preferences: include(delivery_article_id_related: article.id, delivery_message: true),
      )
    end
  end
end
