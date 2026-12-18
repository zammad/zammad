# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_leave_temporary.rb. What the job does with
#   the session is covered by spec/jobs/chat_leave_job_spec.rb.
RSpec.describe Service::Chat::Visitor::Leave, performs_jobs: true do
  subject(:service) { described_class.execute(session_token:) }

  include_context 'with a chat session of a visitor'

  before do
    freeze_time

    allow(Chat).to receive(:broadcast_agent_state_update)
    create(:'chat/agent', updated_by: agent)
    session.update_columns(visitor_heartbeat_at: 10.seconds.ago)
  end

  it 'has the session looked at half a minute later, as the old widget does', :aggregate_failures do
    expect(service).to be(true)

    expect(ChatLeaveJob).to have_been_enqueued.with(session.id, nil, nil).at(a_value_within(5.seconds).of(30.seconds.from_now))
  end

  it 'leaves the session and the agent alone for now', :aggregate_failures do
    service

    expect(session.reload.state).to eq('running')
    expect(chat_messages_to_agent).to be_empty
  end

  # The leave of a page that stays after all, or of one of two tabs, must not end the chat.
  it 'asks the pages of the session that are still there for a beat' do
    allow(Gql::Subscriptions::Chat::Visitor::SessionUpdates).to receive(:trigger)

    service

    expect(Gql::Subscriptions::Chat::Visitor::SessionUpdates)
      .to have_received(:trigger)
      .with({ heartbeat_requested: true }, arguments: { session_token: session.session_id })
  end

  # The beat sent a moment ago would count for two more minutes.
  it 'closes the session of a visitor who stays away, and tells the agent', :aggregate_failures do
    service
    travel described_class::WAIT
    perform_enqueued_jobs

    expect(session.reload.state).to eq('closed')
    expect(chat_messages_to_agent).to include({ 'event' => 'chat_session_left', 'data' => include('realname' => 'Anonymous') })
  end

  # Until the wait is over, the beat the leave itself set back would keep the session as well.
  it 'keeps the session of a visitor who is back by then, e.g. after a reload' do
    service
    Service::Chat::Visitor::Heartbeat.execute(session_token:)
    travel described_class::WAIT
    perform_enqueued_jobs

    expect(session.reload.state).to eq('running')
  end

  # Two page changes within the wait: the job of the first runs while the page after the second loads.
  it 'gives a visitor who leaves again the whole wait anew', :aggregate_failures do
    described_class.execute(session_token:)

    travel 5.seconds
    Service::Chat::Visitor::Heartbeat.execute(session_token:)

    travel 24.seconds
    described_class.execute(session_token:)

    travel 1.second
    ChatLeaveJob.perform_now(session.id, nil, nil)

    expect(session.reload.state).to eq('running')

    travel 29.seconds
    ChatLeaveJob.perform_now(session.id, nil, nil)

    expect(session.reload.state).to eq('closed')
  end

  # A waiting session lives by the beat of its visitor alone.
  context 'with a waiting session, which has no participant yet' do
    let(:session) { create(:'chat/session', chat: topic, state: 'waiting', preferences: { participants: [] }) }

    it 'keeps the visitor on the waiting list who is back by then, e.g. after a reload' do
      service
      Service::Chat::Visitor::Heartbeat.execute(session_token:)
      travel described_class::WAIT
      perform_enqueued_jobs

      expect(session.reload.state).to eq('waiting')
    end

    it 'takes a visitor who stays away off the waiting list' do
      service
      travel described_class::WAIT
      perform_enqueued_jobs

      expect(session.reload.state).to eq('closed')
    end
  end

  context 'with a closed session' do
    let(:session_state) { 'closed' }

    it 'finds no session and enqueues nothing', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat session.')

      expect(ChatLeaveJob).not_to have_been_enqueued
    end
  end
end
