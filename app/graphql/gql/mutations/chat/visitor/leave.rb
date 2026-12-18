# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::Leave < Chat::Visitor::Base
    description 'Tell that the page of the visitor of a chat session unloads; the session is closed half a minute later, unless a heartbeat follows (see heartbeatRequested of chatVisitorSessionUpdates)'

    argument :session_token, String, description: 'Token of the session'

    field :success, Boolean, description: 'Whether the leaving was noted'

    def resolve(session_token:)
      { success: ::Service::Chat::Visitor::Leave.execute(session_token:) }
    end
  end
end
