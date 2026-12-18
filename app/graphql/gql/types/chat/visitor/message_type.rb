# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  class Chat::Visitor::MessageType < Gql::Types::BaseObject
    description 'Message of a chat session, as shown to the visitor'

    field :content, String, null: false, description: 'Sanitized HTML'
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false
    field :from_agent, Boolean, null: false, description: 'Whether the agent wrote the message, and not the visitor'

    def from_agent
      object.created_by_id.present?
    end
  end
end
