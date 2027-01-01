# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

module FilterProcessor::Match::IsAnyOf
  def self.match(value:, match_rule:)
    match_rule.any?(value)
  end
end
