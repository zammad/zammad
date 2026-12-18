# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::Typing < Chat::Visitor::Base
    description 'Show the agent of a chat session that its visitor is typing'

    argument :session_token, String, description: 'Token of the session'

    field :success, Boolean, description: 'Whether the agent was told'

    def resolve(session_token:)
      { success: ::Service::Chat::Visitor::Typing.execute(session_token:) }
    end
  end
end
