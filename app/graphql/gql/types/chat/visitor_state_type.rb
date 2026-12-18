# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  # Computed by Service::Chat::VisitorState. Readable without a user: nothing in here or in the types
  #   below may tell more than the widget shows.
  class Chat::VisitorStateType < Gql::Types::BaseObject
    description 'What the chat widget shows a visitor: whether a chat can be started, or their session'

    field :state, Gql::Types::Enum::Chat::VisitorStateType, null: false
    field :queue_size, Integer, description: 'Waiting visitors of the topic, when its waiting list is full'
    field :position, Integer, description: 'Position of the visitor in the waiting list, for a waiting session'
    field :agent, Gql::Types::Chat::Visitor::AgentType, description: 'The agent of a running session, or the one a transferred session keeps while it waits'
    field :messages, [Gql::Types::Chat::Visitor::MessageType, { null: false }], description: 'The conversation of a running or transferred session so far, oldest first'
  end
end
