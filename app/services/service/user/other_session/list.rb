# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::User::OtherSession::List < Service::Base
  requires_current_user!

  attr_reader :current_session_id

  def initialize(current_session_id:)
    @current_session_id = current_session_id
  end

  def execute
    current_user
      .other_sessions(current_session_id)
      .map { |session| details(session.data) }
      .sort_by { |details| details[:last_active_at] }
      .reverse
  end

  private

  def details(data)
    user_agent = readable_user_agent(data['user_agent'])
    browser    = Browser.new(user_agent, accept_language: 'en-us')

    {
      last_active_at: Time.zone.parse(data['ping']),
      browser:        browser_name(browser, user_agent),
      os:             os_name(browser),
      location:       location(data['geo']),
    }
  end

  def readable_user_agent(user_agent)
    user_agent.to_s.byteslice(0, 2047).force_encoding('UTF-8').scrub('?')
  end

  # Falls back to the user agent, like the name of a device does (see UserDevice.add).
  def browser_name(browser, user_agent)
    return user_agent.presence if browser.unknown?

    browser.name
  end

  def os_name(browser)
    return if browser.platform.unknown?

    browser.platform.to_s.camelize
  end

  def location(geo)
    return if geo.blank?

    [geo['country_name'], geo['city_name']].compact_blank.join(', ').presence
  end
end
