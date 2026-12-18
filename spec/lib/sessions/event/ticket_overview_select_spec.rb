# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Sessions::Event::TicketOverviewSelect do
  let(:user)    { create(:agent) }
  let(:record)  { create(:active_session, user: user) }
  let(:session) { { 'id' => user.id, 'session_id' => record.session_id } }
  let(:event) do
    described_class.new(
      payload:   { 'data' => { 'view' => 'all_open' } },
      session:   session,
      client_id: 'sess_id',
      client:    {},
    )
  end

  it 'remembers the selected overview of the user' do
    event.run

    expect(Sessions::Backend::TicketOverviewList.overview_history_get(user.id)).to eq(['all_open'])
  end

  # The web socket server serves a copy of the session, which no destroyed record reaches.
  context 'when the session was terminated' do
    before { record.destroy! }

    it 'remembers nothing' do
      event.run

      expect(Sessions::Backend::TicketOverviewList.overview_history_get(user.id)).to be_nil
    end
  end
end
