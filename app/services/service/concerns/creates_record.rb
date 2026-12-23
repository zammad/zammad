# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Creates a record of the model named with `creates` if the current user may (`create?` of its policy); the service may
#   prepare the data in `prepare`.
module Service::Concerns::CreatesRecord
  extend ActiveSupport::Concern

  included do
    requires_current_user!

    class_attribute :created_model

    attr_reader :data
  end

  class_methods do
    def creates(model)
      self.created_model = model
    end
  end

  def initialize(data:)
    @data = data
  end

  def execute
    record = created_model.new(prepare(data))
    Pundit.authorize(current_user, record, :create?)

    record.tap(&:save!)
  end

  private

  def prepare(data)
    data
  end
end
