# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Sessions::Event::ChatSessionStart do
  let(:client_id)          { SecureRandom.uuid }
  let(:customer_client_id) { SecureRandom.uuid }
  let(:chat)               { Chat.first }
  let(:chat_session) do
    Sessions.create(customer_client_id, { 'id' => customer.id }, {})
    Sessions.queue(customer_client_id)
    Chat::Session.create(
      chat_id:     chat.id,
      user_id:     nil,
      preferences: { participants: [customer_client_id] },
      state:       'waiting',
    )
  end
  let!(:agent) do
    agent = create(:agent, preferences: { chat: { active: { chat.id.to_s => 'on' } } })
    avatar = Avatar.add(
      object:        'User',
      o_id:          agent.id,
      default:       true,
      resize:        {
        content:   File.binread('test/data/image/1000x1000.png'),
        mime_type: 'image/jpg',
      },
      source:        'web',
      deletable:     true,
      updated_by_id: 1,
      created_by_id: 1,
    )
    Avatar.set_default('User', agent.id, avatar.id)
    agent.image = avatar.store_hash
    agent.save!
    agent
  end
  let!(:customer) { create(:customer) }
  let(:subject_as_agent) do
    Sessions.create(client_id, { 'id' => agent.id }, {})
    Sessions.queue(client_id)
    described_class.new(
      payload:   { 'data' => chat_session.session_id },
      client_id: client_id,
      session:   { 'id' => agent.id },
    )
  end
  let(:chat_message_history) do
    Chat::Message.create!(
      chat_session_id: chat_session.id,
      content:         'some message',
    )
  end

  before do
    Setting.set('chat', true)
  end

  context 'when starting a chat session as customer' do
    let(:subject_as_customer) do
      Sessions.create(client_id, { 'id' => customer.id }, {})
      Sessions.queue(client_id)
      described_class.new(
        payload:   { 'data' => chat_session.session_id },
        client_id: client_id,
        session:   { 'id' => customer.id },
      )
    end

    context 'without chat.agent permissions' do
      it 'send out no_permission event to user' do
        expect(subject_as_customer.run).to be_nil
        messages = Sessions.queue(client_id)
        expect(messages.count).to eq(1)
        expect(messages).to eq([
                                 { 'event' => 'chat_error',
                                   'data'  => {
                                     'state' => 'no_permission'
                                   } }
                               ])
      end
    end
  end

  context 'when starting a chat session with invalid chat_session_id' do
    let(:subject_with_invalid_session_id) do
      described_class.new(
        payload:   { 'data' => 'not_existing_chat_session_id' },
        client_id: client_id,
        session:   { 'id' => agent.id },
      )
    end

    it 'return failed message' do
      expect(subject_with_invalid_session_id.run).to eq(
        event: 'chat_session_start',
        data:  {
          state:   'failed',
          message: 'No session available.',
        },
      )
    end
  end

  context 'when starting a chat session as agent' do
    it 'send out chat_session_start to customer and agent' do
      expect(subject_as_agent.run).to be_nil

      messages_to_customer = Sessions.queue(customer_client_id)
      expect(messages_to_customer.count).to eq(1)
      expect(messages_to_customer[0]).to eq(
        'event' => 'chat_session_start',
        'data'  => {
          'state'      => 'ok',
          'agent'      => {
            'name'   => agent.fullname,
            'avatar' => 'http://zammad.example.com/api/v1/users/image/4cbd23059d5eb008f28a0f8bfbc723be',
          },
          'chat_id'    => chat.id,
          'session_id' => chat_session.session_id,
        },
      )

      messages_to_agent = Sessions.queue(client_id)
      expect(messages_to_agent.count).to eq(1)
      expect(messages_to_agent[0]).to include(
        'event' => 'chat_session_start',
        'data'  => hash_including(
          'session' => hash_including(
            'user_id'     => agent.id,
            'state'       => 'running',
            'preferences' => hash_including(
              'participants' => [customer_client_id, client_id]
            ),
            'id'          => chat_session.id,
            'chat_id'     => chat_session.chat_id,
            'session_id'  => chat_session.session_id,
            'name'        => nil,
          )
        )
      )
    end
  end

  context 'when the agent accepts a chat session' do
    before { allow(Chat).to receive(:broadcast_agent_state_update) }

    # The claim leaves the index to the save that adds the client of the agent as recipient.
    it 'tells the search index about the session', performs_jobs: true do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(true)
      chat_session
      subject_as_agent
      clear_jobs

      expect { subject_as_agent.run }.to have_enqueued_job(SearchIndexJob).with('Chat::Session', chat_session.id)
    end

    # After a transfer, the client of the agent who accepts the session again takes part already, so nothing is saved.
    it 'tells the search index about a session its client took part in before', performs_jobs: true do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(true)
      chat_session.add_recipient(client_id, true)
      subject_as_agent
      clear_jobs

      expect { subject_as_agent.run }.to have_enqueued_job(SearchIndexJob).with('Chat::Session', chat_session.id)
    end

    # The widget of the new stack has no legacy client, it is told through its subscription.
    it 'tells the subscription of the visitor which agent answers' do
      allow(Gql::Subscriptions::Chat::Visitor::SessionUpdates).to receive(:trigger)

      subject_as_agent.run

      expect(Gql::Subscriptions::Chat::Visitor::SessionUpdates)
        .to have_received(:trigger)
        .with({ agent: chat_session.reload.agent_user }, arguments: { session_token: chat_session.session_id })
    end

    it 'tells the agents of the topic, the accepting agent included' do
      subject_as_agent.run

      expect(Chat).to have_received(:broadcast_agent_state_update).with([chat.id], agent_ids: [agent.id])
    end

    # The old interface greets from the browser of the agent, the server doing it as well would greet twice.
    it 'leaves the greeting to the browser of the agent', :aggregate_failures, performs_jobs: true do
      agent.preferences[:chat][:phrase] = { chat.id.to_s => 'Hello, I am Erika' }
      agent.save!
      chat_session
      subject_as_agent
      clear_jobs

      expect { subject_as_agent.run }.not_to have_enqueued_job(ChatGreetingJob)
      expect(Sessions.queue(customer_client_id).pluck('event')).to eq(%w[chat_session_start])
    end
  end

  context 'when another agent claimed the only waiting session first' do
    let(:other_agent) { create(:agent, preferences: { chat: { active: { chat.id.to_s => 'on' } } }) }

    before do
      chat_session
      Chat::Session.claim_next([chat.id], other_agent)
    end

    it 'answers that no session is available and leaves the session to the other agent', :aggregate_failures do
      expect(subject_as_agent.run).to eq(
        event: 'chat_session_start',
        data:  {
          state:   'failed',
          message: 'No session available.',
        },
      )
      expect(chat_session.reload).to have_attributes(state: 'running', user_id: other_agent.id)
    end
  end

  context 'when starting a chat session as agent with alternative_name and no avatar_state' do
    it 'send out chat_session_start to customer (with prepared agent information) and agent' do
      agent.preferences[:chat] ||= {}
      agent.preferences[:chat][:alternative_name] = 'some name'
      agent.preferences[:chat][:avatar_state] = 'disabled'
      agent.save!
      expect(subject_as_agent.run).to be_nil

      messages_to_customer = Sessions.queue(customer_client_id)
      expect(messages_to_customer.count).to eq(1)
      expect(messages_to_customer[0]).to eq(
        'event' => 'chat_session_start',
        'data'  => {
          'state'      => 'ok',
          'agent'      => {
            'name'   => 'some name',
            'avatar' => nil,
          },
          'chat_id'    => chat.id,
          'session_id' => chat_session.session_id,
        },
      )

      messages_to_agent = Sessions.queue(client_id)
      expect(messages_to_agent.count).to eq(1)
      expect(messages_to_agent[0]).to include(
        'event' => 'chat_session_start',
        'data'  => hash_including(
          'session' => hash_including(
            'user_id'     => agent.id,
            'state'       => 'running',
            'preferences' => hash_including(
              'participants' => [customer_client_id, client_id]
            ),
            'id'          => chat_session.id,
            'chat_id'     => chat_session.chat_id,
            'session_id'  => chat_session.session_id,
            'name'        => nil,
          )
        )
      )
    end
  end

  context 'when starting a chat session that has tags' do
    it 'sends the tags to the agent' do
      chat_session.tag_add('vip', 1)
      subject_as_agent.run

      expect(Sessions.queue(client_id).first).to include(
        'data' => hash_including('session' => hash_including('tags' => ['vip']))
      )
    end
  end

  context 'when starting a chat session as agent with transferred conversation' do
    it 'send out chat_session_start to customer and agent with already created messages' do
      chat_message_history
      expect(subject_as_agent.run).to be_nil
      messages_to_customer = Sessions.queue(customer_client_id)
      expect(messages_to_customer.count).to eq(0)

      messages_to_agent = Sessions.queue(client_id)
      expect(messages_to_agent.count).to eq(1)
      expect(messages_to_agent[0]).to include(
        'event' => 'chat_session_start',
        'data'  => hash_including(
          'session' => hash_including(
            'user_id'     => agent.id,
            'state'       => 'running',
            'preferences' => hash_including(
              'participants' => [customer_client_id, client_id]
            ),
            'messages'    => array_including(
              hash_including(
                'content' => 'some message',
              ),
            ),
            'id'          => chat_session.id,
            'chat_id'     => chat_session.chat_id,
            'session_id'  => chat_session.session_id,
            'name'        => nil,
          )
        )
      )
    end

    # The widget of the new stack swaps the agent it shows and keeps its conversation.
    it 'names the agent to the subscription of the visitor' do
      chat_message_history
      allow(Gql::Subscriptions::Chat::Visitor::SessionUpdates).to receive(:trigger)

      subject_as_agent.run

      expect(Gql::Subscriptions::Chat::Visitor::SessionUpdates)
        .to have_received(:trigger)
        .with({ agent: chat_session.reload.agent_user }, arguments: { session_token: chat_session.session_id })
    end
  end

end
