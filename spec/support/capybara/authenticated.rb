# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# This file registers a hook before each system test
# which logs in with/authenticates the admin@example.com account.

# we need to make sure that Capybara is configured/started before
# this hook. Otherwise a login try is performed while the app/puma
# hasn't started yet.
require_relative 'driven_by'

RSpec.configure do |config|

  config.before(:each, browser_app: true) do |example|

    ENV['FAKE_LOGIN_USER_ID'] = nil
    ENV['FAKE_LOGIN_PENDING'] = nil

    # there is no way to authenticated in a not set up system
    next if !example.metadata.fetch(:set_up, true)

    authenticated       = example.metadata.fetch(:authenticated_as, true)
    authentication_type = example.metadata.fetch(:authentication_type, :auto)

    if authentication_type == :form
      credentials = authenticated_as_get_user(authenticated, return_type: :credentials)
      login(**credentials, app: example.metadata[:app]) if credentials

      next
    end

    # The fake login needs the user only, so native specs skip setting a password.
    #   Legacy system specs keep it: some read it back via user.password_plain.
    user = if example.metadata[:type] == :playwright
             authenticated_as_get_user(authenticated, return_type: :fake_login_user)
           else
             credentials = authenticated_as_get_user(authenticated, return_type: :credentials)
             User.find_by!(email: credentials[:username]) if credentials
           end

    next if user.nil?

    ENV['FAKE_LOGIN_USER_ID'] = user.id.to_s

    if %i[desktop_view mobile].exclude?(example.metadata[:app])
      ENV['FAKE_LOGIN_PENDING'] = 'true'
    end
  end
end
