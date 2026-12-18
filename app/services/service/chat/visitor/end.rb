# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_close event, which always closes the session,
#   see Service::Chat::Session::End. A visitor can also give up waiting.
class Service::Chat::Visitor::End < Service::Chat::Visitor::Base
  attr_reader :session_token

  def initialize(session_token:)
    @session_token = session_token
  end

  def execute
    session = open_session(session_token)

    with_open_session(session) { session.update!(state: 'closed') }

    ::Chat.broadcast_agent_state_update([session.chat_id], agent_ids: [session.user_id].compact)
    ::Chat.broadcast_customer_state_update(session.chat_id)

    session.send_to_recipients(
      event: 'chat_session_closed',
      data:  {
        session_id: session.session_id,
        realname:   'Anonymous',
      },
    )

    true
  end
end
