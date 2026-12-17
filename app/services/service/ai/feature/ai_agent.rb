# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::AI::Feature::AIAgent < Service::AI::Feature
  def self.identifier
    'ai_agent'
  end

  def self.lookup_attributes(context_data, _locale)
    {
      identifier:,
      triggered_by:   context_data[:ai_agent],
      related_object: context_data[:ticket],
    }
  end

  def self.lookup_version(context_data, _locale)
    "#{context_data[:ai_agent].id}-#{context_data[:ai_agent].cache_version}"
  end

  def analytics?
    true
  end

  private

  def options
    {
      temperature: 0.3,
    }
  end

  def analytics_context
    { AI::Analytics::Run::STATED_REASON_REQUESTED_KEY => stated_reason_requested? }
  end

  # An AI agent that declares the key itself keeps its type and meaning, so it is not asked for a reason there.
  def stated_reason_requested?
    !context_data[:result_structure].key?(AI::Analytics::Run::STATED_REASON_KEY)
  end

  # The reason comes first, so that it is written before the decision and not made up for it afterwards.
  def prompt_result_structure
    result_structure = context_data[:result_structure]
    return result_structure if !stated_reason_requested?

    { AI::Analytics::Run::STATED_REASON_KEY => 'string' }.merge(result_structure)
  end
end
