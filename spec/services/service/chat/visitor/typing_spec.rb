# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_typing.rb.
RSpec.describe Service::Chat::Visitor::Typing do
  subject(:service) { described_class.execute(session_token:) }

  include_context 'with a chat session of a visitor'

  it 'shows the agent in the old interface that the visitor is typing, as the old widget does', :aggregate_failures do
    expect(service).to be(true)
    expect(chat_messages_to_agent).to eq([
                                           {
                                             'event' => 'chat_session_typing',
                                             'data'  => { 'session_id' => session.session_id, 'user_id' => nil },
                                           },
                                         ])
  end

  it 'shows it to the agent in the new interface' do
    service

    expect(Gql::Subscriptions::Chat::SessionUpdates).to have_received(:trigger).with({ typing: true }, arguments: { session_id: Gql::ZammadSchema.id_from_object(session) })
  end

  it 'stores nothing' do
    expect { service }.not_to change(Chat::Message, :count)
  end

  context 'with a closed session' do
    let(:session_state) { 'closed' }

    it 'finds no session and shows nothing', :aggregate_failures do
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
