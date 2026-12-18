# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Ticket::StateColorCode do
  def color_of(**attributes)
    described_class.execute(ticket: create(:ticket, **attributes))
  end

  it 'colors a new or open ticket as open, a pending one as pending and a closed one as closed', :aggregate_failures do
    expect(color_of(state: Ticket::State.find_by(name: 'new'))).to eq('open')
    expect(color_of(state: Ticket::State.find_by(name: 'pending reminder'), pending_time: 1.day.from_now)).to eq('pending')
    expect(color_of(state: Ticket::State.find_by(name: 'pending close'), pending_time: 1.day.from_now)).to eq('pending')
    expect(color_of(state: Ticket::State.find_by(name: 'closed'))).to eq('closed')
  end

  it 'colors a pending reminder past its time as pending_reached' do
    expect(color_of(state: Ticket::State.find_by(name: 'pending reminder'), pending_time: 1.day.ago)).to eq('pending_reached')
  end

  it 'colors a pending action past its time as pending' do
    expect(color_of(state: Ticket::State.find_by(name: 'pending close'), pending_time: 1.day.ago)).to eq('pending')
  end

  it 'colors an escalating ticket as escalating, whatever its state' do
    ticket = create(:ticket)
    ticket.update_columns(escalation_at: 1.hour.ago)

    expect(described_class.execute(ticket:)).to eq('escalating')
  end

  it 'colors an escalating pending reminder past its time as escalating' do
    ticket = create(:ticket, state: Ticket::State.find_by(name: 'pending reminder'), pending_time: 1.day.ago)
    ticket.update_columns(escalation_at: 1.hour.ago)

    expect(described_class.execute(ticket:)).to eq('escalating')
  end

  it 'colors a ticket built with an unsaved state by that state' do
    state  = build(:ticket_state, state_type: Ticket::StateType.find_by(name: 'closed'))
    ticket = build(:ticket, state:)

    expect(described_class.execute(ticket:)).to eq('closed')
  end

  it 'loads each state and state type only once for many tickets' do
    ids = [
      create_list(:ticket, 3, state: Ticket::State.find_by(name: 'open')),
      create_list(:ticket, 3, state: Ticket::State.find_by(name: 'closed')),
    ].flatten.map(&:id)
    tickets = Ticket.where(id: ids).to_a

    queries = []
    callback = lambda do |*, payload|
      queries << payload[:sql] if payload[:sql].match?(%r{FROM "ticket_state(s|_types)"})
    end

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
      tickets.each { |ticket| described_class.execute(ticket:) }
    end

    expect(queries.size).to eq(4)
  end
end
