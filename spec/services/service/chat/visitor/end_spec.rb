# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_close.rb.
RSpec.describe Service::Chat::Visitor::End do
  subject(:service) { described_class.execute(session_token:) }

  include_context 'with a chat session of a visitor'

  before do
    allow(Chat).to receive(:broadcast_agent_state_update)
    allow(Chat).to receive(:broadcast_customer_state_update)
  end

  it 'closes the session', :aggregate_failures do
    expect(service).to be(true)
    expect(session.reload.state).to eq('closed')
  end

  context 'with a user logged in' do
    subject(:service) { UserInfo.with_user_id(create(:agent).id) { described_class.execute(session_token:) } }

    it 'closes the session without that user as its editor' do
      expect { service }.not_to change { session.reload.updated_by_id }
    end
  end

  it 'tells the agents of the topic, the agent of the session included, and the other waiting visitors', :aggregate_failures do
    service

    expect(Chat).to have_received(:broadcast_agent_state_update).with([topic.id], agent_ids: [agent.id])
    expect(Chat).to have_received(:broadcast_customer_state_update).with(topic.id)
  end

  it 'tells the agent in the old interface that the visitor closed the conversation, as the old widget does' do
    service

    expect(chat_messages_to_agent).to eq([
                                           {
                                             'event' => 'chat_session_closed',
                                             'data'  => { 'session_id' => session.session_id, 'realname' => 'Anonymous' },
                                           },
                                         ])
  end

  it 'tells the agent in the new interface' do
    service

    expect(Gql::Subscriptions::Chat::SessionUpdates).to have_received(:trigger).with({ closed_by: 'Anonymous' }, arguments: { session_id: Gql::ZammadSchema.id_from_object(session) })
  end

  context 'with a session nobody accepted yet' do
    let(:session_state) { 'waiting' }
    let(:session_agent) { nil }

    it 'closes it and tells the agents of the topic', :aggregate_failures do
      service

      expect(session.reload.state).to eq('closed')
      expect(Chat).to have_received(:broadcast_agent_state_update).with([topic.id], agent_ids: [])
    end
  end

  shared_examples 'finding no session' do
    it 'tells nobody', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      expect(Chat).not_to have_received(:broadcast_agent_state_update)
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

  context 'with a session closed after it was loaded' do
    before { close_session_once_loaded }

    include_examples 'finding no session'
  end
end
