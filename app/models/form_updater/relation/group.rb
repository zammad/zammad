# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Relation::Group < FormUpdater::Relation
  def options
    options = Service::EntityAttribute::Type::TicketGroup.option_list_of(items.to_a)

    FormUpdater::OptionList.form_options(options, integer: true, tree: options.any? { |option| option.children.any? })
  end

  def options_key
    Service::EntityAttribute::Type::TicketGroup.option_list_key_of(items.pluck(:id))
  end

  private

  def relation_type
    ::Group
  end

  def order
    { name: :asc }
  end

  def default_scope
    return super if !current_user.permissions?('ticket.agent')

    current_user.groups_access('read')
  end

  # An admin limits records to groups, e.g. text modules, without needing access to the groups as an agent or customer.
  def allowed_scope
    return relation_type.all if relation_scope == :admin

    Pundit.policy_scope!(current_user, relation_type)
  end
end
