# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Which event triggers a push in which state is covered by spec/models/chat/session_spec.rb — this covers
#   the subscription surface only: the payload and who may subscribe, driven by what agents and visitors do.
RSpec.describe Gql::Subscriptions::Chat::Visitor::SessionUpdates, type: :graphql do
  let(:subscription) do
    <<~QUERY
      subscription chatVisitorSessionUpdates($sessionToken: String!) {
        chatVisitorSessionUpdates(sessionToken: $sessionToken) {
          position
          agent {
            name
            avatar
          }
          message {
            content
            fromAgent
          }
          typing
          leftBy
          closedBy
          notice
          heartbeatRequested
        }
      }
    QUERY
  end
  let(:variables)    { { sessionToken: session_token } }
  let(:mock_channel) { build_mock_channel }
  # What the cable hands over for the widget of a website. No user is logged in anywhere in here.
  let(:context)      { { channel: mock_channel, foreign_origin: true, remote_ip: '203.0.113.5', origin: 'https://website.example.com' } }

  let(:chat_enabled)       { true }
  let(:topic)              { create(:chat) }
  let(:agent)              { create(:agent, firstname: 'Erika', lastname: 'Example', preferences: { chat: { active: { topic.id.to_s => 'on' } } }) }
  let(:chat_session_owner) { agent }
  let(:chat_session_state) { 'running' }
  let(:chat_session)       { create(:'chat/session', chat: topic, state: chat_session_state, user: chat_session_owner, preferences: { participants: [] }) }
  let(:session_token)      { chat_session.session_id }

  let(:nothing) { { 'position' => nil, 'agent' => nil, 'message' => nil, 'typing' => nil, 'leftBy' => nil, 'closedBy' => nil, 'notice' => nil, 'heartbeatRequested' => nil } }

  def pushed
    mock_channel.mock_broadcasted_messages.map { |message| message.dig(:result, 'data', 'chatVisitorSessionUpdates') }
  end

  def handle_event_of_agent(event_class, data = {})
    # The legacy handlers run in the websocket server, which has no current user.
    UserInfo.current_user_id = nil

    event_class.new(
      payload:   { 'data' => data.merge('session_id' => chat_session.session_id) },
      client_id: SecureRandom.uuid,
      session:   { 'id' => agent.id },
    ).run
  end

  before do
    Setting.set('chat', chat_enabled)
    allow(Chat).to receive(:broadcast_agent_state_update)

    gql.execute(subscription, variables:, context:)
  end

  it 'subscribes without a user and without an initial payload' do
    expect(gql.result.data).to eq(nothing)
  end

  context 'with a session that waits' do
    let(:chat_session_owner) { nil }
    let(:chat_session_state) { 'waiting' }

    it 'receives its position on the waiting list' do
      Chat.broadcast_customer_state_update(topic.id)

      expect(pushed).to eq([nothing.merge('position' => 1)])
    end

    it 'receives the agent who accepts it, as shown to visitors' do
      agent.preferences[:chat][:alternative_name] = 'Erika from Support'
      agent.save!

      Service::Chat::Session::Accept.with_current_user(agent).execute(topic:)

      expect(pushed).to eq([nothing.merge('agent' => { 'name' => 'Erika from Support', 'avatar' => nil })])
    end
  end

  it 'receives a message of the agent' do
    Service::Chat::Session::MessageAdd.with_current_user(agent).execute(session: chat_session, content: 'How can I help?')

    expect(pushed).to eq([nothing.merge('message' => { 'content' => 'How can I help?', 'fromAgent' => true })])
  end

  # The delivery asks the connection whether its user is still let in, and a visitor has none.
  context 'with a connection that no longer authorizes a user' do
    before { mock_channel.connection = instance_double(ApplicationCable::Connection, still_authorized?: false) }

    it 'receives a message of the agent all the same' do
      Service::Chat::Session::MessageAdd.with_current_user(agent).execute(session: chat_session, content: 'How can I help?')

      expect(pushed).to eq([nothing.merge('message' => { 'content' => 'How can I help?', 'fromAgent' => true })])
    end
  end

  it 'receives a message of an agent in the old interface' do
    handle_event_of_agent(Sessions::Event::ChatSessionMessage, { 'content' => 'How can I help?' })

    expect(pushed).to eq([nothing.merge('message' => { 'content' => 'How can I help?', 'fromAgent' => true })])
  end

  # A subscription has no sender to leave out, the widget goes by who wrote the message.
  it 'receives its own message as one of the visitor' do
    Service::Chat::Visitor::MessageAdd.execute(session_token:, content: 'Hello')

    expect(pushed).to eq([nothing.merge('message' => { 'content' => 'Hello', 'fromAgent' => false })])
  end

  it 'receives that the agent is typing' do
    handle_event_of_agent(Sessions::Event::ChatSessionTyping)

    expect(pushed).to eq([nothing.merge('typing' => true)])
  end

  it 'receives nothing of what is for the agent: its own typing and the page it moved to', :aggregate_failures do
    expect(Service::Chat::Visitor::Typing.execute(session_token:)).to be(true)
    expect(Service::Chat::Visitor::PageChange.execute(session_token:, url: 'https://website.example.com/pricing')).to be(true)

    expect(pushed).to be_empty
  end

  it 'receives that the agent closed the conversation, with the name shown to visitors' do
    Service::Chat::Session::End.with_current_user(agent).execute(session: chat_session)

    expect(pushed).to eq([nothing.merge('closedBy' => 'Erika Example')])
  end

  it 'receives that the cleanup closed the conversation' do
    chat_session.update_columns(updated_at: 10.minutes.ago)

    Chat.cleanup_close

    expect(pushed).to eq([nothing.merge('closedBy' => 'System')])
  end

  it 'receives that the agent of the old interface left' do
    chat_session.update!(preferences: { participants: [SecureRandom.uuid] })

    ChatLeaveJob.perform_now(chat_session.id, chat_session.preferences[:participants].first, { 'id' => agent.id })

    expect(pushed).to eq([nothing.merge('leftBy' => 'Erika Example')])
  end

  it 'receives the notice that the agent transferred the conversation' do
    Service::Chat::Session::Transfer.with_current_user(agent).execute(session: chat_session, topic: create(:chat))

    expect(pushed).to eq([nothing.merge('notice' => 'Conversation is transferred into another chat. Please stay tuned.')])
  end

  # Another tab of the session, or the page that did not unload after all, answers with a beat.
  it 'is asked for a beat when a page of the session says that it unloads', :aggregate_failures do
    Service::Chat::Visitor::Leave.execute(session_token:)

    expect(pushed).to eq([nothing.merge('heartbeatRequested' => true)])

    Service::Chat::Visitor::Heartbeat.execute(session_token:)

    expect(chat_session.reload).to be_visitor_beating
  end

  it 'receives nothing of another session' do
    other_session = create(:'chat/session', chat: topic, state: 'running', user: agent, preferences: { participants: [] })

    Service::Chat::Session::MessageAdd.with_current_user(agent).execute(session: other_session, content: 'How can I help?')

    expect(pushed).to be_empty
  end

  context 'with a closed session' do
    let(:chat_session_state) { 'closed' }

    it 'is not found' do
      expect(gql.result.error).to include('message' => 'Could not find the chat session.', 'extensions' => include('type' => 'ActiveRecord::RecordNotFound'))
    end
  end

  context 'with the ID of the session in place of its token' do
    let(:session_token) { gql.id(chat_session) }

    it 'is not found' do
      expect(gql.result.error_type).to eq(ActiveRecord::RecordNotFound)
    end
  end

  context 'with an unknown token' do
    let(:session_token) { '0' * 32 }

    it 'is not found' do
      expect(gql.result.error_type).to eq(ActiveRecord::RecordNotFound)
    end
  end

  context 'when the chat feature is switched off' do
    let(:chat_enabled) { false }

    it 'is forbidden' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end
end
