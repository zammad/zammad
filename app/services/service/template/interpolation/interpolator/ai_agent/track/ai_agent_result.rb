# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Template::Interpolation::Interpolator::AIAgent::Track::AIAgentResult < Service::Template::Interpolation::Engine::Track
  class << self
    attr_reader :result_structure

    def root?
      true
    end

    def klass
      'Struct::AIAgentResult'
    end

    def functions
      result_structure&.keys || []
    end

    def replacements(result_structure:)
      # Save the result structure for the functions method.
      @result_structure = result_structure

      {
        ai_agent_result: functions,
      }
    end

    def generate(tracks, data)
      ai_agent_result = data[:ai_agent_result]
      return if ai_agent_result.blank?

      # Save the result structure for the functions method.
      @result_structure = data[:result_structure]

      result_struct = Struct.new('AIAgentResult', *result_structure.keys.map(&:to_sym))

      # Ensure values are passed in the correct order by mapping them to the result_structure keys.
      values = result_structure.keys.map { |key| ai_agent_result[key] }

      tracks[:ai_agent_result] = result_struct.new(*values)
    end
  end
end
