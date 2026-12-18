# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::End < Chat::Visitor::Base
    description 'Close a chat session as its visitor, also while still waiting for an agent'

    argument :session_token, String, description: 'Token of the session'

    field :success, Boolean, description: 'Whether the session was closed'

    def resolve(session_token:)
      { success: ::Service::Chat::Visitor::End.execute(session_token:) }
    end
  end
end
