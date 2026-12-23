# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Updates the given record if the current user may (`update?` of its policy); the service may prepare the data in
#   `prepare`.
module Service::Concerns::UpdatesRecord
  extend ActiveSupport::Concern

  included do
    requires_current_user!

    attr_reader :record, :data
  end

  def initialize(record:, data:)
    @record = record
    @data   = data
  end

  def execute
    Pundit.authorize(current_user, record, :update?)

    record.with_lock { record.update!(prepare(data)) }

    record
  end

  private

  def prepare(data)
    data
  end
end
