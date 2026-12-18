# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::Heartbeat < Chat::Visitor::Base
    description 'Keep the visitor of a chat session counted as present; sent when the widget loads with a session and then every half minute'

    argument :session_token, String, description: 'Token of the session'

    field :success, Boolean, description: 'Whether the beat was noted'

    def resolve(session_token:)
      { success: ::Service::Chat::Visitor::Heartbeat.execute(session_token:) }
    end
  end
end
