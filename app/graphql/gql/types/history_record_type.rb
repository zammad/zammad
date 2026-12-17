# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  class HistoryRecordType < Gql::Types::BaseObject
    description 'History record'

    field :issuer, Gql::Types::HistoryRecordIssuerType, null: false, description: 'User or system service who created the history record'
    field :ai_agent_execution, Gql::Types::AI::AgentExecutionType, description: 'Execution of the AI agent that created the history record, if it is known and the user may see it'
    field :events, [HistoryRecordEventType, { null: false }], null: false, description: 'Events of the history record'

    # The history stays readable for a user who may not see the run, so this does not raise.
    def ai_agent_execution
      ai_analytics_run = object[:ai_analytics_run]

      return if !ai_analytics_run
      return if !::AI::Analytics::RunPolicy.new(context.current_user, ai_analytics_run).show?

      ai_analytics_run
    end
  end
end
