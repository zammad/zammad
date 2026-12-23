# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Lists the records of the model named with `lists` that the current user may see, searched and sorted.
module Service::Concerns::ListsRecords
  extend ActiveSupport::Concern

  included do
    requires_current_user!

    class_attribute :listed_model, :search_columns, :sort_columns, :preloaded_associations

    attr_reader :search, :order_by, :order_direction
  end

  class_methods do
    # `sort_columns` are the columns the list may be sorted by, the first being the default: an order by any other
    #   column would let a user infer values the list does not show. `preload` names the associations the list shows,
    #   so they are loaded per page and not per record.
    def lists(model, search_columns:, sort_columns:, preload: [])
      self.listed_model           = model
      self.search_columns         = search_columns
      self.sort_columns           = sort_columns
      self.preloaded_associations = preload
    end
  end

  def initialize(search: nil, order_by: nil, order_direction: nil)
    @search          = search
    @order_by        = order_by
    @order_direction = order_direction
  end

  def execute
    scope = Pundit.policy_scope!(current_user, listed_model)
    scope = scope.preload(*preloaded_associations) if preloaded_associations.present?
    scope = filter(scope) if search.present?

    # The id as tiebreaker keeps the offsets the cursors encode stable between pages.
    scope.reorder(order_column => direction, id: :asc)
  end

  private

  def filter(scope)
    pattern    = "%#{ActiveRecord::Base.sanitize_sql_like(search)}%"
    conditions = search_columns.map { |column| listed_model.arel_table[column].matches(pattern) }

    scope.where(conditions.reduce(:or))
  end

  def order_column
    column = order_by.to_s.underscore

    sort_columns.include?(column) ? column : sort_columns.first
  end

  def direction
    order_direction.to_s.casecmp?('desc') ? :desc : :asc
  end
end
