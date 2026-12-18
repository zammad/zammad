# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Chat::Session, type: :model do

  describe '.find_open_by_token' do
    let(:state)   { 'waiting' }
    let(:session) { create(:'chat/session', chat: create(:chat), state:) }

    it 'finds a waiting session by its token' do
      expect(described_class.find_open_by_token(session.session_id)).to eq(session)
    end

    context 'with a running session' do
      let(:state) { 'running' }

      it 'finds it' do
        expect(described_class.find_open_by_token(session.session_id)).to eq(session)
      end
    end

    context 'with a closed session' do
      let(:state) { 'closed' }

      it 'finds nothing' do
        expect(described_class.find_open_by_token(session.session_id)).to be_nil
      end
    end

    it 'finds nothing by an ID, an unknown token or no token', :aggregate_failures do
      expect(described_class.find_open_by_token(session.id.to_s)).to be_nil
      expect(described_class.find_open_by_token(session.to_global_id.to_s)).to be_nil
      expect(described_class.find_open_by_token('0' * 32)).to be_nil
      expect(described_class.find_open_by_token(nil)).to be_nil
    end

    it 'raises for a closed or unknown session when asked to', :aggregate_failures do
      expect(described_class.find_open_by_token!(session.session_id)).to eq(session)
      expect { described_class.find_open_by_token!('0' * 32) }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      session.update!(state: 'closed')

      expect { described_class.find_open_by_token!(session.session_id) }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')
    end

    it 'does not ask the database for a string it refuses' do
      expect(described_class.find_open_by_token("#{session.session_id}\u0000")).to be_nil
    end
  end

  describe '#position' do
    let(:topic)       { create(:chat) }
    let(:other_topic) { create(:chat) }
    let(:session)     { create(:'chat/session', chat: topic, state: 'waiting') }

    before do
      travel_to(2.minutes.ago) { create(:'chat/session', chat: other_topic, state: 'waiting') }
      travel_to(1.minute.ago) { create(:'chat/session', chat: topic, state: 'waiting') }
      travel_to(1.minute.ago) { create(:'chat/session', chat: topic, state: 'running') }
    end

    it 'counts the waiting sessions of the topic up to the session' do
      expect(session.position).to eq(2)
    end

    it 'is none for a session that does not wait' do
      session.update!(state: 'running')

      expect(session.position).to be_nil
    end
  end

  describe '.search_index_attribute_lookup' do
    subject(:chat_session) { create(:'chat/session', user: chat_user, chat: chat) }

    let(:chat_message) { create(:'chat/message', chat_session: chat_session) }

    let(:chat)      { create(:chat) }
    let(:chat_user) { create(:agent) }

    before do
      chat_message
    end

    it 'verify message attribute' do
      expect(chat_session.search_index_attribute_lookup['messages']).not_to eq []
    end

    it 'verify user attribute' do
      expect(chat_session.search_index_attribute_lookup['user']['id']).to eq chat_user.id
    end

    it 'verify chat attribute' do
      expect(chat_session.search_index_attribute_lookup['chat']['name']).to eq chat.name
    end
  end

  describe '#running_for?' do
    let(:agent)   { create(:agent) }
    let(:session) { create(:'chat/session', chat: create(:chat), state:, user: agent) }
    let(:state)   { 'running' }

    it 'is true for the agent of a running session' do
      expect(session).to be_running_for(agent)
    end

    it 'is false for another agent' do
      expect(session).not_to be_running_for(create(:agent))
    end

    %w[waiting closed].each do |other_state|
      context "with a #{other_state} session that keeps its agent" do
        let(:state) { other_state }

        it 'is false' do
          expect(session).not_to be_running_for(agent)
        end
      end
    end
  end

  describe '.active_chats_by_user_id' do
    let(:agent)        { create(:agent) }
    let(:chat_session) { create(:'chat/session', chat: create(:chat), state: 'running', user: agent) }

    before { chat_session.tag_add('vip', 1) }

    it 'includes the tags of the session' do
      expect(described_class.active_chats_by_user_id(agent.id)).to contain_exactly(hash_including('id' => chat_session.id, 'tags' => ['vip']))
    end
  end

  describe '#recipients_active?' do
    let(:chat)                  { create(:chat) }
    let(:agent)                 { create(:agent) }
    let(:customer_client)       { SecureRandom.uuid }
    let(:agent_client)          { SecureRandom.uuid }
    let(:previous_agent_client) { SecureRandom.uuid }
    let(:state)                 { 'running' }
    let(:participants)          { [customer_client, agent_client] }
    let(:session)               { create(:'chat/session', chat:, state:, user: agent, preferences: { participants: }) }

    # The widget of a customer connects without a login, the clients of agents carry their user.
    def connect_customer
      Sessions.create(customer_client, {}, {})
    end

    def connect_agent
      Sessions.create(agent_client, { 'id' => agent.id }, {})
    end

    def connect_previous_agent
      Sessions.create(previous_agent_client, { 'id' => create(:agent).id }, {})
    end

    def beat(time)
      create(:'chat/agent', updated_by: agent).update_columns(updated_at: time)
    end

    after do
      [customer_client, agent_client, previous_agent_client].each { |client_id| Sessions.destroy(client_id) }
    end

    context 'with a running session of an agent of the old UI' do
      it 'is true while both are connected' do
        connect_customer
        connect_agent

        expect(session).to be_recipients_active
      end

      it 'is false once the customer is gone, however fresh the beat of the agent is' do
        connect_agent
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is false once the agent is gone and their beat is stale' do
        connect_customer
        beat(3.minutes.ago)

        expect(session).not_to be_recipients_active
      end
    end

    context 'with a running session of an agent of the new UI, who has no client' do
      let(:participants) { [customer_client] }

      before { connect_customer }

      it 'is true while the customer is connected and the agent beats' do
        beat(1.minute.ago)

        expect(session).to be_recipients_active
      end

      it 'is false once the beat is older than two minutes' do
        beat(3.minutes.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is false without any beat' do
        expect(session).not_to be_recipients_active
      end

      it 'is false once the customer is gone, however fresh the beat is' do
        Sessions.destroy(customer_client)
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end
    end

    # A transfer in the old UI leaves the client of the agent among the participants, and an accept in the
    #   new UI adds none.
    context 'with a running session that an agent of the old UI transferred and one of the new UI took' do
      let(:participants) { [customer_client, previous_agent_client] }

      before { connect_previous_agent }

      it 'is true while the customer is connected and the agent beats' do
        connect_customer
        beat(1.minute.ago)

        expect(session).to be_recipients_active
      end

      it 'is false once the customer is gone, however long the previous agent stays' do
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is false once the agent is gone, however long the previous agent stays' do
        connect_customer
        beat(3.minutes.ago)

        expect(session).not_to be_recipients_active
      end
    end

    context 'with a waiting session' do
      let(:state) { 'waiting' }

      it 'is false with one connected participant, whoever it is' do
        connect_customer
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is true with two connected participants' do
        connect_customer
        connect_agent

        expect(session).to be_recipients_active
      end
    end

    # The widget of the new stack is no client of the legacy websocket, its beat tells that the visitor is there.
    context 'with a running session of a visitor without a client, whose widget beats' do
      let(:participants) { [] }

      def visitor_beat(time)
        session.update_columns(visitor_heartbeat_at: time)
      end

      it 'is true while the visitor beats and the agent of the new UI beats' do
        visitor_beat(1.minute.ago)
        beat(1.minute.ago)

        expect(session).to be_recipients_active
      end

      it 'is false once the beat of the visitor is older than two minutes' do
        visitor_beat(3.minutes.ago)
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is false without any beat of the visitor' do
        visitor_beat(nil)
        beat(10.seconds.ago)

        expect(session).not_to be_recipients_active
      end

      it 'is false once the agent is gone, however fresh the beat of the visitor is' do
        visitor_beat(10.seconds.ago)
        beat(3.minutes.ago)

        expect(session).not_to be_recipients_active
      end

      context 'with an agent of the old UI' do
        let(:participants) { [agent_client] }

        before { connect_agent }

        it 'is true while the visitor beats' do
          visitor_beat(1.minute.ago)

          expect(session).to be_recipients_active
        end

        it 'is false once the beat of the visitor is stale' do
          visitor_beat(3.minutes.ago)

          expect(session).not_to be_recipients_active
        end
      end
    end

    context 'with a waiting session of a visitor without a client, whose widget beats' do
      let(:state)        { 'waiting' }
      let(:participants) { [] }

      before { session.update_columns(visitor_heartbeat_at: 10.seconds.ago) }

      it 'is true with the beat alone, whether an agent had it or not', :aggregate_failures do
        expect(session).to be_recipients_active

        session.update_columns(user_id: nil)

        expect(session.reload).to be_recipients_active
      end

      # What takes an abandoned entry off the waiting list.
      it 'is false once the beat of the visitor is stale' do
        session.update_columns(visitor_heartbeat_at: 3.minutes.ago)

        expect(session).not_to be_recipients_active
      end

      context 'when an agent of the old UI transferred it, whose client stays' do
        let(:participants) { [previous_agent_client] }

        before { connect_previous_agent }

        it 'is false once the beat of the visitor is stale' do
          session.update_columns(visitor_heartbeat_at: 3.minutes.ago)

          expect(session).not_to be_recipients_active
        end
      end
    end

    context 'without participants' do
      let(:session) { create(:'chat/session', chat:, state: 'running', user: agent) }

      it 'is true' do
        expect(session).to be_recipients_active
      end
    end
  end

  describe '.claim_next' do
    let(:chat)        { create(:chat, name: 'Support') }
    let(:other_chat)  { create(:chat, name: 'Sales') }
    let(:agent)       { create(:agent) }
    let(:other_agent) { create(:agent) }

    def waiting_session(created_at:, chat: self.chat)
      create(:'chat/session', chat:, state: 'waiting', created_at:)
    end

    it 'hands the oldest waiting session of the topics to the agent', :aggregate_failures do
      newer = waiting_session(created_at: 5.minutes.ago)
      older = waiting_session(created_at: 10.minutes.ago)

      claimed = described_class.claim_next([chat.id], agent)

      expect(claimed).to eq(older)
      expect(claimed).to have_attributes(state: 'running', user_id: agent.id)
      expect(newer.reload).to have_attributes(state: 'waiting', user_id: nil)
    end

    it 'only looks at the given topics' do
      waiting_session(created_at: 10.minutes.ago, chat: other_chat)
      wanted = waiting_session(created_at: 5.minutes.ago)

      expect(described_class.claim_next([chat.id], agent)).to eq(wanted)
    end

    it 'returns nothing for an empty queue' do
      create(:'chat/session', chat:, state: 'running', user: other_agent)

      expect(described_class.claim_next([chat.id], agent)).to be_nil
    end

    it 'leaves the update time of the session fresh, which the cleanup relies on' do
      session = waiting_session(created_at: 10.minutes.ago)
      session.update_columns(updated_at: 10.minutes.ago)

      expect(described_class.claim_next([chat.id], agent).updated_at).to be_within(1.minute).of(Time.zone.now)
    end

    it 'goes on with the next session when another agent wins the first one meanwhile', :aggregate_failures do
      first  = waiting_session(created_at: 10.minutes.ago)
      second = waiting_session(created_at: 5.minutes.ago)

      # The other agent is quicker, between the list of candidates and the claim.
      raced      = false
      subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
        next if raced || payload[:sql].exclude?('SELECT "chat_sessions"."id"')

        raced = true
        described_class.where(id: first.id).update_all(state: 'running', user_id: other_agent.id)
      end

      claimed = described_class.claim_next([chat.id], agent)

      expect(claimed).to eq(second)
      expect(first.reload).to have_attributes(state: 'running', user_id: other_agent.id)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it 'leaves a session that was moved to another topic meanwhile', :aggregate_failures do
      first  = waiting_session(created_at: 10.minutes.ago)
      second = waiting_session(created_at: 5.minutes.ago)

      # Another agent claims it and transfers it, so it waits again, but in a topic not asked for.
      raced      = false
      subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
        next if raced || payload[:sql].exclude?('SELECT "chat_sessions"."id"')

        raced = true
        described_class.where(id: first.id).update_all(chat_id: other_chat.id, user_id: other_agent.id)
      end

      claimed = described_class.claim_next([chat.id], agent)

      expect(claimed).to eq(second)
      expect(first.reload).to have_attributes(state: 'waiting', chat_id: other_chat.id, user_id: other_agent.id)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it 'returns nothing when the other agent wins the last waiting session' do
      first = waiting_session(created_at: 10.minutes.ago)

      raced      = false
      subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
        next if raced || payload[:sql].exclude?('SELECT "chat_sessions"."id"')

        raced = true
        described_class.where(id: first.id).update_all(state: 'running', user_id: other_agent.id)
      end

      expect(described_class.claim_next([chat.id], agent)).to be_nil
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    # The legacy accept saves the session afterwards, which tells the index on its own.
    it 'leaves the search index to the caller', performs_jobs: true do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(true)
      waiting_session(created_at: 10.minutes.ago)
      agent
      clear_jobs

      expect { described_class.claim_next([chat.id], agent) }
        .not_to have_enqueued_job(SearchIndexJob)
    end
  end

  describe '#search_index_update_after_claim', performs_jobs: true do
    let!(:session) { create(:'chat/session', chat: create(:chat), state: 'running') }

    before { clear_jobs }

    it 'tells the search index about the session' do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(true)

      expect { session.search_index_update_after_claim }
        .to have_enqueued_job(SearchIndexJob).with('Chat::Session', session.id)
    end

    it 'tells the search index about the associations of the session' do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(true)

      expect { session.search_index_update_after_claim }
        .to have_enqueued_job(SearchIndexAssociationsJob).with('Chat::Session', session.id)
    end

    it 'does nothing without a search index' do
      allow(SearchIndexBackend).to receive(:enabled?).and_return(false)

      expect { session.search_index_update_after_claim }
        .not_to have_enqueued_job(SearchIndexJob)
    end
  end

  describe '#conversation_underway?' do
    let(:chat_session) { create(:'chat/session', chat: create(:chat)) }

    it 'is not before the first message' do
      expect(chat_session).not_to be_conversation_underway
    end

    it 'is once a message was written' do
      create(:'chat/message', chat_session:)

      expect(chat_session).to be_conversation_underway
    end
  end

  describe '#send_start_to_customer' do
    let(:agent)        { create(:agent) }
    let(:client_id)    { SecureRandom.uuid }
    let(:chat_session) { create(:'chat/session', chat: create(:chat), state: 'running', user: agent, preferences: { participants: [client_id] }) }

    let(:visitor_subscription)           { Gql::Subscriptions::Chat::Visitor::SessionUpdates }
    let(:visitor_subscription_arguments) { { session_token: chat_session.session_id } }

    before do
      allow(Sessions).to receive(:send)
      allow(visitor_subscription).to receive(:trigger)
    end

    it 'tells the customer which agent answers and says so', :aggregate_failures do
      expect(chat_session.send_start_to_customer).to be(true)
      expect(Sessions).to have_received(:send).with(client_id, include(event: 'chat_session_start'))
    end

    # An agent transferred it, and the next one accepts it.
    context 'when the conversation is underway' do
      before { create(:'chat/message', chat_session:) }

      it 'starts nothing for the legacy clients and says so', :aggregate_failures do
        expect(chat_session.send_start_to_customer).to be(false)
        expect(Sessions).not_to have_received(:send)
      end

      it 'names the agent to the subscription of the visitor' do
        chat_session.send_start_to_customer

        expect(visitor_subscription).to have_received(:trigger).with({ agent: chat_session.agent_user }, arguments: visitor_subscription_arguments)
      end
    end
  end

  describe '#send_to_recipients' do
    let(:agent)                  { create(:agent) }
    let(:client_id)              { SecureRandom.uuid }
    let(:state)                  { 'running' }
    let(:user)                   { agent }
    let(:chat_session)           { create(:'chat/session', chat: create(:chat), state:, user:, preferences: { participants: [client_id] }) }
    let(:chat_message)           { create(:'chat/message', chat_session:) }
    let(:subscription)           { Gql::Subscriptions::Chat::SessionUpdates }
    let(:subscription_arguments) { { session_id: Gql::ZammadSchema.id_from_object(chat_session) } }

    let(:visitor_subscription)           { Gql::Subscriptions::Chat::Visitor::SessionUpdates }
    let(:visitor_subscription_arguments) { { session_token: chat_session.session_id } }

    before do
      allow(Sessions).to receive(:send)
      allow(subscription).to receive(:trigger)
      allow(visitor_subscription).to receive(:trigger)
    end

    it 'triggers the subscription of the session for a message' do
      chat_session.send_to_recipients({ event: 'chat_session_message', data: { message: chat_message } })

      expect(subscription).to have_received(:trigger).with({ message: chat_message }, arguments: subscription_arguments)
    end

    {
      'chat_session_notice' => [{ message: 'The customer moved on' }, { notice: 'The customer moved on' }],
      'chat_session_typing' => [{ user_id: nil }, { typing: true }],
      'chat_session_left'   => [{ realname: 'Anonymous' }, { left_by: 'Anonymous' }],
      'chat_session_closed' => [{ realname: 'System' }, { closed_by: 'System' }],
    }.each do |event, (data, payload)|
      it "triggers the subscription of the session for #{event}" do
        chat_session.send_to_recipients({ event:, data: })

        expect(subscription).to have_received(:trigger).with(payload, arguments: subscription_arguments)
      end
    end

    it 'delivers to the legacy clients as before' do
      message = { event: 'chat_session_notice', data: { message: 'The customer moved on' } }

      chat_session.send_to_recipients(message)

      expect(Sessions).to have_received(:send).with(client_id, message)
    end

    it 'triggers although the legacy client that caused the event is left out', :aggregate_failures do
      message = { event: 'chat_session_typing', data: { user_id: nil } }

      chat_session.send_to_recipients(message, client_id)

      expect(Sessions).not_to have_received(:send).with(client_id, anything)
      expect(subscription).to have_received(:trigger)
    end

    it 'does not trigger for what the agent types themself' do
      chat_session.send_to_recipients({ event: 'chat_session_typing', data: { user_id: agent.id } })

      expect(subscription).not_to have_received(:trigger)
    end

    %w[chat_session_queue chat_session_start].each do |event|
      it "does not trigger for #{event}, which is for the customer only" do
        chat_session.send_to_recipients({ event:, data: { state: 'ok' } })

        expect(subscription).not_to have_received(:trigger)
      end
    end

    # A transfer puts the session back into a queue without taking it from its agent.
    context 'when the session was sent back to a queue' do
      let(:state) { 'waiting' }

      it 'does not trigger' do
        chat_session.send_to_recipients({ event: 'chat_session_notice', data: { message: 'The customer moved on' } })

        expect(subscription).not_to have_received(:trigger)
      end
    end

    context 'when no agent runs the session yet' do
      let(:state) { 'waiting' }
      let(:user)  { nil }

      it 'does not trigger' do
        chat_session.send_to_recipients({ event: 'chat_session_notice', data: { message: 'The customer moved on' } })

        expect(subscription).not_to have_received(:trigger)
      end
    end

    describe 'the subscription of the visitor' do
      it 'is triggered for a message, by the token of the session' do
        chat_session.send_to_recipients({ event: 'chat_session_message', data: { message: chat_message } })

        expect(visitor_subscription).to have_received(:trigger).with({ message: chat_message }, arguments: visitor_subscription_arguments)
      end

      {
        'chat_session_queue'  => [{ state: 'queue', position: 2 }, { position: 2 }],
        'chat_session_start'  => [{ state: 'ok', agent: { name: 'Erika', avatar: nil }, chat_id: 1 }, { agent: { name: 'Erika', avatar: nil } }],
        'chat_session_typing' => [{ user_id: 2 }, { typing: true }],
        'chat_session_left'   => [{ realname: 'Erika' }, { left_by: 'Erika' }],
        'chat_session_closed' => [{ realname: 'System' }, { closed_by: 'System' }],
      }.each do |event, (data, payload)|
        it "is triggered for #{event}" do
          chat_session.send_to_recipients({ event:, data: })

          expect(visitor_subscription).to have_received(:trigger).with(payload, arguments: visitor_subscription_arguments)
        end
      end

      it 'is not triggered for what the visitor types themself' do
        chat_session.send_to_recipients({ event: 'chat_session_typing', data: { user_id: nil } })

        expect(visitor_subscription).not_to have_received(:trigger)
      end

      it 'is triggered for a notice, e.g. of a transfer' do
        chat_session.send_to_recipients({ event: 'chat_session_notice', data: { message: 'Conversation is transferred into another chat. Please stay tuned.' } })

        expect(visitor_subscription).to have_received(:trigger).with({ notice: 'Conversation is transferred into another chat. Please stay tuned.' }, arguments: visitor_subscription_arguments)
      end

      it 'is not triggered for a notice the visitor caused, which is for the agent only' do
        chat_session.send_to_recipients({ event: 'chat_session_notice', data: { message: 'https://website.example.com/contact', from_visitor: true } })

        expect(visitor_subscription).not_to have_received(:trigger)
      end

      it 'is not triggered for a start without an agent to show' do
        chat_session.send_to_recipients({ event: 'chat_session_start', data: { state: 'ok', agent: nil } })

        expect(visitor_subscription).not_to have_received(:trigger)
      end

      # The position is sent exactly while the agent subscription stays silent.
      context 'when no agent runs the session yet' do
        let(:state) { 'waiting' }
        let(:user)  { nil }

        it 'is triggered, unlike the one of the agent', :aggregate_failures do
          chat_session.send_to_recipients({ event: 'chat_session_queue', data: { state: 'queue', position: 1 } })

          expect(visitor_subscription).to have_received(:trigger).with({ position: 1 }, arguments: visitor_subscription_arguments)
          expect(subscription).not_to have_received(:trigger)
        end
      end

      context 'when the session was sent back to a queue' do
        let(:state) { 'waiting' }

        it 'is triggered, unlike the one of the agent', :aggregate_failures do
          chat_session.send_to_recipients({ event: 'chat_session_message', data: { message: chat_message } })

          expect(visitor_subscription).to have_received(:trigger).with({ message: chat_message }, arguments: visitor_subscription_arguments)
          expect(subscription).not_to have_received(:trigger)
        end
      end
    end
  end
end
