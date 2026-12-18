# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What the beat is good for is covered by spec/models/chat/session_spec.rb (#recipients_active?).
RSpec.describe Service::Chat::Visitor::Heartbeat do
  subject(:service) { described_class.execute(session_token:) }

  include_context 'with a chat session of a visitor'

  before { session.update_columns(updated_at: 10.minutes.ago, visitor_heartbeat_at: 3.minutes.ago) }

  it 'notes that the visitor is there', :aggregate_failures do
    expect(service).to be(true)
    expect(session.reload.visitor_heartbeat_at).to be_within(1.minute).of(Time.current)
  end

  # The clean-up looks at the sessions that were not updated for a while, presence must not hide one from it.
  it 'leaves the update time of the session alone' do
    expect { service }.not_to change { session.reload.updated_at }
  end

  it 'tells nobody' do
    service

    expect(chat_messages_to_agent).to be_empty
  end

  context 'with a waiting session' do
    let(:session_state) { 'waiting' }
    let(:session_agent) { nil }

    it 'notes it as well' do
      service

      expect(session.reload.visitor_heartbeat_at).to be_within(1.minute).of(Time.current)
    end
  end

  context 'with a closed session' do
    let(:session_state) { 'closed' }

    it 'finds no session and notes nothing', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      expect(session.reload.visitor_heartbeat_at).to be_within(1.minute).of(3.minutes.ago)
    end
  end
end
