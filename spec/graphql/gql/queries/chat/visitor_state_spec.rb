# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Which state a visitor gets is covered by spec/services/service/chat/visitor_state_spec.rb —
#   this covers the GraphQL surface only.
RSpec.describe Gql::Queries::Chat::VisitorState, type: :graphql do
  let(:query) do
    <<~GQL
      query chatVisitorState($topicId: Int!, $sessionToken: String) {
        chatVisitorState(topicId: $topicId, sessionToken: $sessionToken) {
          state
          queueSize
          position
          agent {
            name
            avatar
          }
          messages {
            content
            createdAt
            fromAgent
          }
        }
      }
    GQL
  end

  let(:topic)         { create(:chat, max_queue: 1) }
  let(:agent)         { create(:agent, firstname: 'Erika', lastname: 'Mustermann') }
  let(:session_token) { nil }
  let(:variables)     { { topicId: topic.id, sessionToken: session_token } }
  let(:context)       { { remote_ip: '203.0.113.5', origin: 'https://website.example.com' } }

  before do
    Setting.set('chat', true)
    create(:'chat/agent', updated_by: agent, created_by: agent)
  end

  # No user is logged in anywhere in here: the widget of a website has none.
  it 'tells that a chat can be started' do
    gql.execute(query, variables:, context:)

    expect(gql.result.data).to eq('state' => 'online', 'queueSize' => nil, 'position' => nil, 'agent' => nil, 'messages' => nil)
  end

  it 'serves the widget of a foreign website' do
    gql.execute(query, variables:, context: context.merge(foreign_origin: true))

    expect(gql.result.data).to include('state' => 'online')
  end

  it 'answers the state instead of an error when the chat feature is switched off' do
    Setting.set('chat', false)

    gql.execute(query, variables:, context:)

    expect(gql.result.data).to include('state' => 'disabled')
  end

  it 'returns the size of a full waiting list' do
    create(:'chat/session', chat: topic, state: 'waiting')

    gql.execute(query, variables:, context:)

    expect(gql.result.data).to include('state' => 'queue_full', 'queueSize' => 1)
  end

  it 'hands the token of the session and, from the context, the IP address and the website to the service' do
    allow(Service::Chat::VisitorState).to receive(:execute).and_call_original

    gql.execute(query, variables: variables.merge(sessionToken: 'a' * 32), context:)

    expect(Service::Chat::VisitorState)
      .to have_received(:execute)
      .with(topic_id: topic.id, session_token: 'a' * 32, remote_ip: '203.0.113.5', origin: 'https://website.example.com')
  end

  context 'with a waiting session of the visitor' do
    let(:session_token) { create(:'chat/session', chat: topic, state: 'waiting').session_id }

    it 'returns the position in the waiting list' do
      gql.execute(query, variables:, context:)

      expect(gql.result.data).to include('state' => 'waiting', 'position' => 1, 'agent' => nil, 'messages' => nil)
    end
  end

  context 'with a running session of the visitor' do
    let(:session)       { create(:'chat/session', chat: topic, state: 'running', user: agent) }
    let(:session_token) { session.session_id }
    let!(:request)      { travel_to(1.minute.ago) { create(:'chat/message', chat_session: session, content: 'Hello', created_by_id: nil) } }
    let!(:reply)        { create(:'chat/message', chat_session: session, content: 'Hi <b>there</b>', created_by: agent) }

    # Skips the check that the avatar exists in the store.
    before { agent.update_columns(image: 'abc123') }

    it 'returns the agent and the conversation' do
      gql.execute(query, variables:, context:)

      expect(gql.result.data).to eq(
        'state'     => 'running',
        'queueSize' => nil,
        'position'  => nil,
        'agent'     => { 'name' => 'Erika Mustermann', 'avatar' => "http://#{Setting.get('fqdn')}/api/v1/users/image/abc123" },
        'messages'  => [
          { 'content' => 'Hello', 'createdAt' => request.created_at.iso8601, 'fromAgent' => false },
          { 'content' => 'Hi <b>there</b>', 'createdAt' => reply.created_at.iso8601, 'fromAgent' => true },
        ],
      )
    end

    it 'does not find the session by its GraphQL ID' do
      gql.execute(query, variables: variables.merge(sessionToken: gql.id(session)), context:)

      expect(gql.result.data).to include('state' => 'online', 'messages' => nil)
    end
  end

  # What a visitor must never read: the agent types carry the IP address and the location of
  #   the visitor, and the user record of the agent with the real name.
  it 'has no field of the agent types in its schema' do
    fields = %w[ChatVisitorState ChatVisitorAgent ChatVisitorMessage].index_with do |type|
      Gql::ZammadSchema.get_type(type).fields.keys
    end

    expect(fields).to eq(
      'ChatVisitorState'   => %w[state queueSize position agent messages],
      'ChatVisitorAgent'   => %w[name avatar],
      'ChatVisitorMessage' => %w[content createdAt fromAgent],
    )
  end
end
