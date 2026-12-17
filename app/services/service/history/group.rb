# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Create a list of grouped history records by given interval and issuer for a
# given object.
#
# An entry in the list contains the following information:
# - created_at: The timestamp when the group was created.
# - records:    The records that were grouped by the given interval.
#
# The created_at timestamp is the start of the interval rounded to seconds.
#
# A record contains the following information:
# - issuer:           The issuer who created the record.
# - ai_analytics_run: The run of an AI agent that wrote the events, if known.
# - events:           The events triggered by the issuer.
#
# For the events, see Service::History::List. (The issuer is removed in the
# event, to avoid redundancy.)
#
# Example:
# Service::History::Group.with_current_user(current_user).execute(object: ticket)
# # => [
# #      {
# #        created_at: ActiveRecord::DateTime,
# #        records:    [
# #          {
# #            issuer: User,
# #            events: [
# #              {
# #                created_at: ActiveRecord::DateTime,
# #                action:     'created',
# #                object:     Ticket,
# #                attribute:  nil,
# #                changes:    { from: nil, to: nil }
# #              },
# #            ]
# #          }
# #        ]
# #      }
# #    ]
class Service::History::Group < Service::Base
  requires_current_user!

  INTERVAL = 15.seconds

  attr_reader :object, :interval

  def initialize(object:, interval: INTERVAL)
    @object = object
    @interval = interval
  end

  def execute
    list = Service::History::List
      .with_current_user(current_user)
      .execute(object:)

    group_by_time_and_issuer(list, interval)
  end

  private

  # Group records by given interval and issuers; an AI agent that ran more than once in an interval gets a record per run.
  def group_by_time_and_issuer(list, interval)
    start_time = list.first&.dig(:created_at).to_i

    list
      .group_by { |record| [(record[:created_at].to_i - start_time) / interval, record[:issuer], ai_analytics_runs[record[:history_id]]] }
      .map do |(_, issuer, ai_analytics_run), records|
        {
          created_at:       records.first[:created_at],
          issuer:           issuer,
          ai_analytics_run: ai_analytics_run,
          events:           records.map { |record| record.except(:issuer, :history_id) }
        }
      end
      .group_by { |record| (record[:created_at].to_i - start_time) / interval }
      .map do |_, grouped_records|
        {
          created_at: grouped_records.first[:created_at],
          records:    grouped_records.map { |record| record.slice(:issuer, :ai_analytics_run, :events) }
        }
      end
  end

  def ai_analytics_runs
    @ai_analytics_runs ||= Service::AI::Agent::Run::HistoryLookup.execute(object:)
  end
end
