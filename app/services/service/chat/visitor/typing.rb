# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_typing event. Nothing is stored.
class Service::Chat::Visitor::Typing < Service::Chat::Visitor::Base
  attr_reader :session_token

  def initialize(session_token:)
    @session_token = session_token
  end

  def execute
    session = open_session(session_token)

    # No user: the typing of anyone but the agent of the session is shown to that agent.
    session.send_to_recipients(
      event: 'chat_session_typing',
      data:  {
        session_id: session.session_id,
        user_id:    nil,
      },
    )

    true
  end
end
