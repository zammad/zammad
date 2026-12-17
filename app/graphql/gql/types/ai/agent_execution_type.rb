# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::AI
  class AgentExecutionType < Gql::Types::BaseObject
    description 'An execution of an AI agent, resolved from its AI::Analytics::Run'

    field :stated_reason, String, description: 'The reason the AI agent gave for its result, if one is stored'
    field :analytics, Gql::Types::AI::Analytics::MetadataType, null: false, description: 'Analytics metadata of the execution, to give feedback on it'

    def analytics
      Gql::Loaders::AI::Analytics::UsageLoader.for(context.current_user).load(object).then do |usage|
        {
          run:   object,
          usage: usage && { user_has_provided_feedback: !usage.rating.nil? },
        }
      end
    end
  end
end
