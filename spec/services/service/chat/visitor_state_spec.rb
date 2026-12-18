# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Chat::VisitorState do
  subject(:state) { described_class.execute(topic_id:, session_token:, remote_ip:, origin:) }

  let(:topic)         { create(:chat, max_queue: 2) }
  let(:other_topic)   { create(:chat) }
  let(:topic_id)      { topic.id }
  let(:session_token) { nil }
  let(:remote_ip)     { '203.0.113.5' }
  let(:origin)        { 'https://website.example.com' }
  let(:agent)         { create(:agent, firstname: 'Erika', lastname: 'Mustermann') }

  def make_available(user)
    create(:'chat/agent', updated_by: user, created_by: user)
  end

  before { Setting.set('chat', true) }

  context 'when the chat feature is switched off' do
    before do
      make_available(agent)
      Setting.set('chat', false)
    end

    it { is_expected.to eq(state: 'disabled') }
  end

  context 'when no agent is available' do
    it { is_expected.to include(state: 'offline') }
  end

  context 'when an agent is available' do
    before { make_available(agent) }

    it { is_expected.to include(state: 'online') }

    context 'with a topic that does not exist' do
      let(:topic_id) { 0 }

      it { is_expected.to eq(state: 'unavailable') }
    end

    context 'with a topic that is switched off' do
      let(:topic) { create(:chat, active: false) }

      it { is_expected.to eq(state: 'unavailable') }
    end

    context 'when the waiting list is full' do
      before do
        create_list(:'chat/session', 2, chat: topic, state: 'waiting')
        create(:'chat/session', chat: other_topic, state: 'waiting')
      end

      it { is_expected.to eq(state: 'queue_full', queue_size: 2) }
    end

    describe 'restrictions of the topic' do
      context 'with the IP address of the visitor blocked' do
        let(:topic) { create(:chat, block_ip: '198.51.100.1;203.0.113.*') }

        it { is_expected.to eq(state: 'unavailable') }
      end

      context 'with another IP address blocked' do
        let(:topic) { create(:chat, block_ip: '198.51.100.1') }

        it { is_expected.to include(state: 'online') }
      end

      context 'with a blocked country' do
        let(:topic) { create(:chat, block_country: 'AU;CH') }

        # Within a few seconds: the widget waits 15 for the answer.
        before { allow(Service::GeoIp).to receive(:location).with(remote_ip, timeout: 2).and_return({ 'country_code' => country_code }) }

        context 'when the visitor comes from it' do
          let(:country_code) { 'CH' }

          it { is_expected.to eq(state: 'unavailable') }
        end

        context 'when the visitor comes from elsewhere' do
          let(:country_code) { 'DE' }

          it { is_expected.to include(state: 'online') }
        end
      end

      context 'with allowed websites' do
        let(:topic) { create(:chat, allowed_websites: 'zammad.com;website.example.com') }

        it { is_expected.to include(state: 'online') }

        context 'when the visitor comes from another website' do
          let(:origin) { 'https://other.example.org' }

          it { is_expected.to eq(state: 'unavailable') }
        end

        context 'when the website is not known' do
          let(:origin) { nil }

          it { is_expected.to eq(state: 'unavailable') }
        end
      end

      # The restrictions decide before the session does, as in the legacy event.
      context 'when a restricted visitor has a session' do
        let(:topic)         { create(:chat, block_ip: remote_ip) }
        let(:session_token) { create(:'chat/session', chat: topic, state: 'waiting').session_id }

        it { is_expected.to eq(state: 'unavailable') }
      end
    end

    describe 'session of the visitor' do
      let(:session)       { create(:'chat/session', chat: topic, state: session_state, user: session_agent) }
      let(:session_state) { 'running' }
      let(:session_agent) { agent }
      let(:session_token) { session.session_id }

      context 'when it is waiting' do
        let(:session_state) { 'waiting' }
        let(:session_agent) { nil }

        before { travel_to(1.minute.ago) { create(:'chat/session', chat: topic, state: 'waiting') } }

        it { is_expected.to eq(state: 'waiting', position: 2) }

        # Only a script gets a message past the waiting list of the widget.
        context 'when the visitor wrote already' do
          before { create(:'chat/message', chat_session: session, created_by_id: nil) }

          it { is_expected.to eq(state: 'waiting', position: 2) }
        end
      end

      context 'when it is running' do
        let!(:reply)   { create(:'chat/message', chat_session: session, content: 'Hi there', created_by: agent) }
        let!(:request) { travel_to(1.minute.ago) { create(:'chat/message', chat_session: session, content: 'Hello', created_by_id: nil) } }

        it 'returns the agent as shown to visitors and the conversation, oldest first', :aggregate_failures do
          expect(state).to include(state: 'running', agent: { name: 'Erika Mustermann', avatar: nil })
          expect(state[:messages]).to eq([request, reply])
        end

        context 'when the agent chose another name for chats' do
          let(:agent) { create(:agent, preferences: { chat: { alternative_name: 'Support Team' } }) }

          it 'returns that name' do
            expect(state[:agent]).to include(name: 'Support Team')
          end
        end

        context 'when its agent no longer exists' do
          let(:session_agent) { nil }

          it { is_expected.to include(state: 'online') }
        end
      end

      context 'when it is closed' do
        let(:session_state) { 'closed' }

        it { is_expected.to include(state: 'online') }
      end

      # The widget of the website still names the topic the chat started in.
      context 'when an agent transferred it to another topic' do
        let(:session) { create(:'chat/session', chat: topic, state: 'running', user: agent, preferences: { participants: [] }) }

        before { Service::Chat::Session::Transfer.with_current_user(agent).execute(session:, topic: other_topic) }

        it { is_expected.to eq(state: 'waiting', position: 1) }

        # The accept of the next agent sends the visitor no start then.
        context 'when the conversation is underway' do
          let!(:reply)   { create(:'chat/message', chat_session: session, content: 'Hi there', created_by: agent) }
          let!(:request) { travel_to(1.minute.ago) { create(:'chat/message', chat_session: session, content: 'Hello', created_by_id: nil) } }

          it 'returns the agent it keeps and the conversation next to the position', :aggregate_failures do
            expect(state).to include(state: 'waiting', position: 1, agent: { name: 'Erika Mustermann', avatar: nil })
            expect(state[:messages]).to eq([request, reply])
          end
        end

        context 'when an agent of that topic accepted it' do
          before { session.reload.update!(state: 'running') }

          it { is_expected.to include(state: 'running', agent: { name: 'Erika Mustermann', avatar: nil }) }
        end
      end

      context 'when the token is not known' do
        let(:session_token) { 'unknown' }

        it { is_expected.to include(state: 'online') }
      end

      context 'when the token is a string the database refuses' do
        let(:session_token) { "#{session.session_id}\u0000" }

        it { is_expected.to include(state: 'online') }
      end

      # The token is the visitor's only credential, the guessable IDs of the record must not work.
      context 'when the session is named by an ID' do
        before { session }

        context 'with the internal ID' do
          let(:session_token) { session.id.to_s }

          it { is_expected.to include(state: 'online') }
        end

        context 'with the GraphQL ID' do
          let(:session_token) { session.to_global_id.to_s }

          it { is_expected.to include(state: 'online') }
        end
      end
    end
  end
end
