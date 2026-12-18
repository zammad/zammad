# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::PageChange < Chat::Visitor::Base
    description 'Tell the agent of a chat session which page its visitor is on now'

    argument :session_token, String, description: 'Token of the session'
    argument :url, String, description: 'Address of the page'

    field :success, Boolean, description: 'Whether the agent was told, which takes a web address'

    def resolve(session_token:, url:)
      { success: ::Service::Chat::Visitor::PageChange.execute(session_token:, url:) }
    end
  end
end
