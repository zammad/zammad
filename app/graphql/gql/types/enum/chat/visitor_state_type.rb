# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Enum
  class Chat::VisitorStateType < BaseEnum
    description 'What a chat topic offers a visitor, or the state of the session they started'

    value 'disabled', 'The chat feature is switched off'
    value 'unavailable', 'The topic does not exist or is not offered to this visitor'
    value 'offline', 'No agent is available for the topic'
    value 'queue_full', 'The waiting list of the topic is full'
    value 'online', 'A chat can be started'
    value 'waiting', 'The visitor has a session in the waiting list'
    value 'running', 'The visitor has a session with an agent'
  end
end
