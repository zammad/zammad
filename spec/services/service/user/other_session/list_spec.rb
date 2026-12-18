# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Which sessions count as the other ones is covered in spec/models/user/terminates_sessions_spec.rb.
RSpec.describe Service::User::OtherSession::List do
  subject(:service_result) do
    described_class.with_current_user(user).execute(current_session_id: current_session.session_id)
  end

  let(:user)            { create(:agent) }
  let(:current_session) { create(:active_session, user: user) }
  let(:last_active_at)  { 1.hour.ago.change(usec: 0) }
  let(:user_agent)      { 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:120.0) Gecko/20100101 Firefox/120.0' }
  let(:geo)             { { 'country_name' => 'Germany', 'city_name' => 'Berlin' } }

  # A real session stores the time as text (see ApplicationController::HasUser#session_update).
  def create_other_session(ping: last_active_at, **data)
    create(:active_session, data: { 'user_id' => user.id, 'ping' => ping.iso8601, **data.stringify_keys })
  end

  before { current_session }

  it 'requires a current user' do
    expect { described_class.execute(current_session_id: current_session.session_id) }
      .to raise_error(%r{Current user is required})
  end

  context 'with another session' do
    before { create_other_session(user_agent:, geo:) }

    it 'returns what is known about it' do
      expect(service_result).to eq([{ last_active_at:, browser: 'Firefox', os: 'Mac', location: 'Germany, Berlin' }])
    end
  end

  context 'with several other sessions' do
    before do
      create_other_session(ping: 2.days.ago, user_agent: 'older')
      create_other_session(ping: 1.minute.ago, user_agent: 'newest')
      create_other_session(ping: 1.day.ago, user_agent: 'newer')
    end

    it 'returns the most recently active one first' do
      expect(service_result.pluck(:browser)).to eq(%w[newest newer older])
    end
  end

  context 'with a user agent that is no known browser' do
    before { create_other_session(user_agent: 'curl/8.4.0') }

    it 'returns the user agent as the browser', :aggregate_failures do
      expect(service_result.first).to include(browser: 'curl/8.4.0', os: nil)
    end
  end

  # The client decides what it sends, and one such session must not make the whole list fail.
  context 'with a user agent longer than the browser detection accepts' do
    before { create_other_session(user_agent: 'a' * 3000) }

    it 'returns the shortened user agent as the browser' do
      expect(service_result.first).to include(browser: 'a' * 2047)
    end
  end

  context 'with a user agent that is no valid text' do
    before { create_other_session(user_agent: "M\xFCller/1.0".b) }

    it 'returns the readable part as the browser' do
      expect(service_result.first).to include(browser: 'M?ller/1.0')
    end
  end

  context 'without a user agent' do
    before { create_other_session }

    it 'returns no browser', :aggregate_failures do
      expect(service_result.first).to include(browser: nil, os: nil)
    end
  end

  context 'without a location' do
    before { create_other_session(user_agent:) }

    it 'returns no location' do
      expect(service_result.first).to include(location: nil)
    end
  end

  context 'with a location that has a country only' do
    before { create_other_session(geo: { 'country_name' => 'Germany' }) }

    it 'returns the country' do
      expect(service_result.first).to include(location: 'Germany')
    end
  end

  context 'without another session' do
    it 'returns nothing' do
      expect(service_result).to be_empty
    end
  end
end
