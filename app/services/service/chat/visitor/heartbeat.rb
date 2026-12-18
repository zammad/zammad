# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Keeps the visitor of a chat session counted as present, see ::Chat::Session#recipients_active?. The
#   widget has no legacy client whose connection would tell.
class Service::Chat::Visitor::Heartbeat < Service::Chat::Visitor::Base
  attr_reader :session_token

  def initialize(session_token:)
    @session_token = session_token
  end

  def execute
    # Only the beat moves: the clean-up goes by the update time, which presence must not renew.
    open_session(session_token).update_columns(visitor_heartbeat_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

    true
  end
end
