# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Relation
  attr_reader :context, :current_user, :data, :filter_ids, :relation_scope

  def initialize(context:, current_user:, data: {}, filter_ids: nil, relation_scope: :default)
    @context = context
    @current_user = current_user
    @data = data
    @filter_ids = filter_ids
    @relation_scope = relation_scope
  end

  def options
    items.map do |item|
      { value: item.id, label: display_name(item) }
    end
  end

  # Everything #options is built from, so that the same key stands for the same options: the items in their order, each
  #   with what its option reads of it. A relation whose options take more than its items adds that, or has no key.
  #
  # @return [Object, nil] nil for options that are built on every request
  def options_key
    [self.class.name, items.pluck(:id, *options_key_columns)]
  end

  private

  def order
    { id: :asc }
  end

  def display_name(item)
    item.name
  end

  # What #display_name reads of an item, for #options_key: the time of its last change stands for all of it.
  def options_key_columns
    %i[updated_at]
  end

  def relation_type
    raise NotImplementedError
  end

  # Scope of items returned when no explicit filter_ids are supplied. Default
  # is "nothing" — subclasses opt in by returning the set of items the
  # current user is allowed to see (e.g. via policy scope or a permission-
  # restricted association). Used by the advanced search filter form updater
  # so each filter field is pre-populated with everything the user could pick.
  def default_scope
    relation_type.none
  end

  # Scope of the admin forms (`relation_scope :admin` in the updater): the records an admin may choose from,
  #   independent of what the admin could use as an agent. Still narrowed down by #allowed_scope.
  def admin_scope
    relation_type.column_names.include?('active') ? relation_type.where(active: true) : relation_type.all
  end

  # Items the current user may see at all. The filter ids come from the request or from core
  #   workflow, so they only ever narrow this down. Every relation has to declare it.
  def allowed_scope
    raise "#{self.class.name} needs to declare the items the current user may see."
  end

  def items
    @items ||= begin
      scope = if !filter_ids.nil?
                relation_type.where(id: filter_ids)
              elsif relation_scope == :admin
                admin_scope
              else
                default_scope
              end

      scope.and(allowed_scope).reorder(order)
    end
  end
end
