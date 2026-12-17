# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::AI::Analytics::GenerateReport::WithUsages < Service::AI::Analytics::GenerateReport::Base
  def self.excel_sheet_class
    ExcelSheet::AI::Analytics::WithUsage
  end

  private

  def base_scope
    super.where("error IS NULL OR error = '{}'::jsonb")
  end

  def build_struct_from_record(record)
    {
      **record.slice(*RUN_ATTRIBUTES).symbolize_keys,
      locale: record.locale&.locale,
      **usage_attributes(record),
      **ai_agent_attributes(record),
    }
  end

  def usage_attributes(record)
    likes_count    = record.usages.filter { it.rating == true }.size
    dislikes_count = record.usages.filter { it.rating == false }.size
    comments       = record.usages
      .filter { it.comment.present? }
      .map { |usage| usage.slice(:user_id, :comment, :created_at, :rating).merge(user_login: usage.user.login) }
    ratings        = record.usages
      .filter { !it.rating.nil? }
      .map { |usage| usage.slice(:user_id, :rating).merge(user_login: usage.user.login) }

    {
      usages_count:   record.usages.size,
      likes_count:,
      dislikes_count:,
      ratings:,
      comments:,
    }
  end

  def ai_agent_attributes(record)
    return { ai_agent_name: nil, ticket_number: nil, stated_reason: nil } if !ai_agent_run?(record)

    {
      ai_agent_name: record.triggered_by&.name,
      ticket_number: record.related_object&.number,
      stated_reason: record.stated_reason,
    }
  end

  def ai_agent_run?(record)
    record.identifier == Service::AI::Feature::AIAgent.identifier
  end

  def enrich_batch(batch)
    batch.includes(:locale, usages: :user)
  end

  # The related objects of other AI services, like the articles of translations, are not shown.
  def preload_records(records)
    ActiveRecord::Associations::Preloader
      .new(records: records.select { ai_agent_run?(it) }, associations: %i[triggered_by related_object])
      .call
  end
end
