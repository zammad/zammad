# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::MessageAdd < Chat::Visitor::Base
    description 'Write a message to a chat session as its visitor'

    argument :session_token, String, description: 'Token of the session'
    argument :content, String, description: 'The message, as HTML'

    field :message, Gql::Types::Chat::Visitor::MessageType, description: 'The written message, sanitized'

    def resolve(session_token:, content:)
      { message: ::Service::Chat::Visitor::MessageAdd.execute(session_token:, content:) }
    rescue Exceptions::UnprocessableContent => e
      error_response({ message: e.message })
    end
  end
end
