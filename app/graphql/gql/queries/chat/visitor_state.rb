# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class Chat::VisitorState < BaseQuery
    description 'Fetch what the chat widget needs on a page load: whether a chat can be started for the topic, or the session of the visitor to go on with'

    argument :topic_id, Integer, description: 'Internal ID of the chat topic'
    argument :session_token, String, required: false, description: 'Token of the session the visitor started earlier'

    allow_foreign_origin_access!

    type Gql::Types::Chat::VisitorStateType, null: false

    def resolve(topic_id:, session_token: nil)
      ::Service::Chat::VisitorState.execute(
        topic_id:,
        session_token:,
        remote_ip:     context[:remote_ip],
        origin:        context[:origin],
      )
    end
  end
end
