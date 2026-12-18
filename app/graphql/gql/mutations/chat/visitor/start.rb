# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Chat::Visitor::Start < Chat::Visitor::Base
    description 'Start a chat session as the visitor of a website, who then waits for an agent'

    argument :topic_id, Integer, description: 'Internal ID of the chat topic'
    argument :url, String, required: false, description: 'Address of the page the visitor is on'

    field :session_token, String, description: 'Token that names the session from now on, known to the visitor only' # rubocop:disable Zammad/GraphqlForbidSensitiveFields -- Handed to the visitor who started the session, as their credential for it.
    field :position, Integer, description: 'Position of the visitor in the waiting list'

    def resolve(topic_id:, url: nil)
      result = ::Service::Chat::Visitor::Start.execute(topic_id:, url:, remote_ip: context[:remote_ip], origin: context[:origin])

      { session_token: result[:session].session_id, position: result[:position] }
    end
  end
end
