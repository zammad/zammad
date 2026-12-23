# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::OperationLogFilter
  # A setting value can be inline or supplied by a variable of any name. Only
  # the field name is fixed, even when the client aliases it.
  def self.filter!(operation)
    return if !operation.is_a?(Hash) || !operation['query'].to_s.match?(%r{\bsettingUpdate\b})

    operation['query'] = ActiveSupport::ParameterFilter::FILTERED
    operation['variables'] = ActiveSupport::ParameterFilter::FILTERED if operation.key?('variables')
  end
end
