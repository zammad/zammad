# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  # The plain hash from ::Chat::Session#agent_user.
  class Chat::Visitor::AgentType < Gql::Types::BaseObject
    description 'The agent of a chat session, as shown to the visitor'

    field :name, String, null: false, description: 'The name the agent chose for chats, otherwise their full name'
    field :avatar, String, description: 'Address of the avatar, unless the agent hides it in chats'
  end
end
