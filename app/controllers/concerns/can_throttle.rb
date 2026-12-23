# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module CanThrottle
  extend ActiveSupport::Concern

  private

  def throttle!(limit:, period:, by_identifier: nil)
    OperationsRateLimiter
      .new(limit:, period:, operation: "#{controller_path}##{action_name}")
      .ensure_within_limits!(by_ip: request.remote_ip, by_identifier:)
  end
end
