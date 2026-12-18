# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_leave_temporary event, sent when the page of the
#   visitor unloads. A visitor who is back by the time the job runs, e.g. after a reload, keeps the chat.
class Service::Chat::Visitor::Leave < Service::Chat::Visitor::Base
  WAIT = 30.seconds

  attr_reader :session_token

  def initialize(session_token:)
    @session_token = session_token
  end

  def execute
    session = open_session(session_token)

    # Counted as present for as long as the job waits, which a whole beat would exceed. With no beat
    #   at all, the job of a leave before this one would close the chat during the wait of this one.
    session.update_columns(visitor_heartbeat_at: (::Chat::Session::VISITOR_HEARTBEAT_WINDOW - WAIT).ago) # rubocop:disable Rails/SkipsModelValidations

    # No legacy client to leave out of the notice, and no user whose name it would carry.
    ChatLeaveJob.set(wait: WAIT).perform_later(session.id, nil, nil)

    # A page that is still there answers with a beat: one that stays after all, another tab of the
    #   session, or the page that follows and whose first beat came before this.
    Gql::Subscriptions::Chat::Visitor::SessionUpdates.trigger(
      { heartbeat_requested: true },
      arguments: { session_token: session.session_id },
    )

    true
  end
end
