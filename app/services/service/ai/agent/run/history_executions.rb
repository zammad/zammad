# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Lists the AI agent runs that wrote history entries of an object, as far as the current user may see
#   them, with the reason the AI agent gave and whether the user gave feedback on them already.
class Service::AI::Agent::Run::HistoryExecutions < Service::Base
  requires_current_user!

  attr_reader :object

  def initialize(object:)
    @object = object
  end

  def execute
    runs.map do |run|
      {
        run_id:                     run.id,
        history_ids:                run.history_ids,
        stated_reason:              run.stated_reason,
        user_has_provided_feedback: rated_run_ids.include?(run.id),
      }
    end
  end

  private

  # The history stays readable for a user who may not see a run, so runs are left out instead of raising.
  def runs
    @runs ||= Service::AI::Agent::Run::HistoryLookup
      .execute(object:)
      .values
      .uniq
      .select { |run| AI::Analytics::RunPolicy.new(current_user, run).show? }
  end

  def rated_run_ids
    @rated_run_ids ||= AI::Analytics::Usage
      .where(ai_analytics_run: runs, user: current_user)
      .where.not(rating: nil)
      .pluck(:ai_analytics_run_id)
      .to_set
  end
end
