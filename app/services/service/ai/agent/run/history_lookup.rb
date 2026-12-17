# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Maps the history entries of an object to the AI agent runs that wrote them.
class Service::AI::Agent::Run::HistoryLookup < Service::Base
  attr_reader :object

  def initialize(object:)
    @object = object
  end

  # @return [Hash{Integer => AI::Analytics::Run}] the run by the id of each history entry it wrote
  def execute
    runs.each_with_object({}) do |run, result|
      run.history_ids.each { |history_id| result[history_id] = run }
    end
  end

  private

  # The payload holds the full prompts and is not needed to show a run. The related object is needed
  #   to check the access to each run, and is the same record for all of them when preloaded.
  def runs
    AI::Analytics::Run
      .select(AI::Analytics::Run.column_names - ['payload'])
      .where(identifier: Service::AI::Feature::AIAgent.identifier, related_object: object)
      .where("jsonb_exists(context, 'history_ids')")
      .preload(:related_object)
  end
end
