# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Loads the usages of one user for the listed runs in one query, so a history with many AI agent
#   executions does not ask once per execution.
class Gql::Loaders::AI::Analytics::UsageLoader < GraphQL::Batch::Loader
  attr_reader :user

  def initialize(user)
    super()
    @user = user
  end

  def perform(ai_analytics_runs)
    usages = ::AI::Analytics::Usage
      .where(ai_analytics_run: ai_analytics_runs, user:)
      .index_by(&:ai_analytics_run_id)

    ai_analytics_runs.each { |ai_analytics_run| fulfill(ai_analytics_run, usages[ai_analytics_run.id]) }
  end
end
