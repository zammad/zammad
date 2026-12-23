# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Relation::EmailAddress < FormUpdater::Relation
  private

  def relation_type
    ::EmailAddress
  end

  def order
    { name: :asc }
  end

  def display_name(item)
    "#{item.name} <#{item.email}>"
  end

  # Group admins choose the sending address of a group.
  def allowed_scope
    return relation_type.none if !current_user.permissions?(['ticket.agent', 'admin.channel_email', 'admin.group'])

    relation_type.all
  end
end
