# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# A chat session with the legacy client of its agent, for what a visitor does to it.
RSpec.shared_context 'with a chat session of a visitor' do
  let(:topic)           { create(:chat) }
  let(:agent)           { create(:agent) }
  let(:agent_client_id) { SecureRandom.uuid }
  let(:session_state)   { 'running' }
  let(:session_agent)   { agent }
  let(:session)         { create(:'chat/session', chat: topic, state: session_state, user: session_agent, preferences: { participants: [agent_client_id] }) }
  let(:session_token)   { session.session_id }

  # The queue also carries the collection updates for users created meanwhile.
  def chat_messages_to_agent
    Sessions.queue(agent_client_id).select { |message| message['event'].start_with?('chat_') }
  end

  # The row changes behind the session the service loaded, as another request would.
  def close_session_once_loaded
    allow(Chat::Session).to receive(:find_open_by_token).and_wrap_original do |original, *args|
      original.call(*args).tap { Chat::Session.where(id: session.id).update_all(state: 'closed') } # rubocop:disable Rails/SkipsModelValidations
    end
  end

  before do
    Setting.set('chat', true)

    Sessions.create(agent_client_id, { 'id' => agent.id }, {})
    Sessions.queue(agent_client_id)

    allow(Gql::Subscriptions::Chat::SessionUpdates).to receive(:trigger)
  end

  after { Sessions.destroy(agent_client_id) }
end
