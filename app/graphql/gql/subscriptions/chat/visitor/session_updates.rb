# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Subscriptions
  class Chat::Visitor::SessionUpdates < BaseSubscription
    description 'What happens in the chat session of a visitor of a website'

    allow_foreign_origin_access!
    requires_enabled_setting 'chat'

    argument :session_token, String, description: 'Token of the session'

    field :position, Integer, null: true, description: 'Position on the waiting list, while no agent has accepted the session'
    field :agent, Gql::Types::Chat::Visitor::AgentType, null: true, description: 'An agent accepted the session'
    field :message, Gql::Types::Chat::Visitor::MessageType, null: true, description: 'A message was added to the conversation, by the agent or by the visitor'
    field :typing, GraphQL::Types::Boolean, null: true, description: 'The agent is typing'
    field :left_by, String, null: true, description: 'Name shown with the notice that the other side left the conversation'
    field :closed_by, String, null: true, description: 'Name shown with the notice that the conversation was closed'
    field :notice, String, null: true, description: 'Notice for the visitor in English, e.g. that the conversation was transferred into another chat topic'
    field :heartbeat_requested, GraphQL::Types::Boolean, null: true, description: 'A page of the session said that it unloads; a page that is still there sends a heartbeat at once, or the session is closed'

    # The topic names the stream, and the cable writes the names of its streams to the log: with a
    #   digest in place of the token, the log holds nothing that opens the session of a visitor.
    def self.topic_for(arguments:, field:, scope:)
      super(arguments: arguments.transform_values { |value| Digest::SHA256.hexdigest(value.to_s) }, field:, scope:)
    end

    def subscribe(session_token:)
      ::Chat::Session.find_open_by_token!(session_token)

      {}
    end

    def update(session_token:)
      object
    end
  end
end
