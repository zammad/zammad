# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_message.rb.
RSpec.describe Service::Chat::Visitor::MessageAdd do
  subject(:service) { described_class.execute(session_token:, content:) }

  let(:content) { 'Hello, I need help.' }

  include_context 'with a chat session of a visitor'

  it 'stores the message without an author', :aggregate_failures do
    expect(service).to be_a(Chat::Message).and have_attributes(chat_session_id: session.id, content: 'Hello, I need help.', created_by_id: nil)
    expect(session.messages.count).to eq(1)
  end

  # The widget can run in a browser that is logged in to Zammad as well.
  context 'with a user logged in' do
    subject(:service) { UserInfo.with_user_id(agent.id) { described_class.execute(session_token:, content:) } }

    it 'stores the message without an author all the same' do
      expect(service).to have_attributes(created_by_id: nil)
    end
  end

  context 'with content that is not safe' do
    let(:content) { '<b>Hello</b><script>alert(1)</script>' }

    it 'sanitizes it like any message' do
      expect(service.content).to eq('<b>Hello</b>')
    end
  end

  it 'hands the message to the agent in the old interface, as the old widget does' do
    message = service

    expect(chat_messages_to_agent).to match([
                                              {
                                                'event' => 'chat_session_message',
                                                'data'  => {
                                                  'session_id' => session.session_id,
                                                  'message'    => hash_including('id' => message.id, 'content' => 'Hello, I need help.', 'created_by_id' => nil),
                                                },
                                              },
                                            ])
  end

  it 'hands the message to the agent in the new interface' do
    message = service

    expect(Gql::Subscriptions::Chat::SessionUpdates).to have_received(:trigger).with({ message: }, arguments: { session_id: Gql::ZammadSchema.id_from_object(session) })
  end

  # The subscription of the agent loads the message from the database.
  it 'hands the message out only once the transaction it was written in is committed', :aggregate_failures do
    ActiveRecord::Base.transaction do
      service

      expect(chat_messages_to_agent).to be_empty
    end

    expect(chat_messages_to_agent.pluck('event')).to eq(['chat_session_message'])
  end

  # A transferred conversation goes on while it waits for the next agent.
  context 'with a waiting session' do
    let(:session_state) { 'waiting' }

    it 'stores the message' do
      expect { service }.to change { session.messages.count }.by(1)
    end
  end

  context 'without content' do
    let(:content) { ' ' }

    it 'is refused and stores nothing', :aggregate_failures do
      expect { service }.to raise_error(Exceptions::UnprocessableContent, 'The message must not be empty.')

      expect(session.messages).to be_empty
      expect(chat_messages_to_agent).to be_empty
    end
  end

  shared_examples 'finding no session' do
    it 'neither stores nor delivers the message', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      expect(Chat::Message.where(chat_session_id: session.id)).to be_empty
      expect(chat_messages_to_agent).to be_empty
    end
  end

  context 'with a closed session' do
    let(:session_state) { 'closed' }

    include_examples 'finding no session'
  end

  context 'with a token that is not known' do
    let(:session_token) { '0' * 32 }

    include_examples 'finding no session'
  end

  context 'with the ID of the session in place of its token' do
    let(:session_token) { session.id.to_s }

    include_examples 'finding no session'
  end

  context 'with a session closed after it was loaded' do
    before { close_session_once_loaded }

    include_examples 'finding no session'
  end
end
