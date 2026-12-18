# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_notice.rb.
RSpec.describe Service::Chat::Visitor::PageChange do
  subject(:service) { described_class.execute(session_token:, url:) }

  let(:url) { 'https://website.example.com/contact' }

  include_context 'with a chat session of a visitor'

  it 'tells the agent in the old interface the page, as the old widget does', :aggregate_failures do
    expect(service).to be(true)
    expect(chat_messages_to_agent).to eq([
                                           {
                                             'event' => 'chat_session_notice',
                                             'data'  => { 'session_id' => session.session_id, 'message' => 'https://website.example.com/contact', 'from_visitor' => true },
                                           },
                                         ])
  end

  it 'tells the agent in the new interface' do
    service

    expect(Gql::Subscriptions::Chat::SessionUpdates).to have_received(:trigger).with({ notice: 'https://website.example.com/contact' }, arguments: { session_id: Gql::ZammadSchema.id_from_object(session) })
  end

  it 'tells the visitor nothing, it is their own page' do
    allow(Gql::Subscriptions::Chat::Visitor::SessionUpdates).to receive(:trigger)

    service

    expect(Gql::Subscriptions::Chat::Visitor::SessionUpdates).not_to have_received(:trigger)
  end

  it 'leaves the page the chat was started on as it is' do
    expect { service }.not_to change { session.reload.preferences }
  end

  ['javascript:alert(1)', 'Please open evil.example.com', ''].each do |text|
    context "with #{text.inspect} in place of a web address" do
      let(:url) { text }

      it 'tells the agent nothing', :aggregate_failures do
        expect(service).to be(false)
        expect(chat_messages_to_agent).to be_empty
      end
    end
  end

  context 'with a closed session' do
    let(:session_state) { 'closed' }

    it 'finds no session and tells nothing', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      expect(chat_messages_to_agent).to be_empty
    end
  end

  context 'with a token that is not known' do
    let(:session_token) { '0' * 32 }

    it 'finds no session' do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')
    end
  end
end
