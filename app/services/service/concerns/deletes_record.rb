# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Deletes the given record if the current user may (`destroy?` of its policy). Models referenced by other objects
#   refuse it themselves (e.g. EnsuresNoRelatedObjects).
module Service::Concerns::DeletesRecord
  extend ActiveSupport::Concern

  included do
    requires_current_user!

    attr_reader :record
  end

  def initialize(record:)
    @record = record
  end

  def execute
    Pundit.authorize(current_user, record, :destroy?)

    record.destroy!
  end
end
