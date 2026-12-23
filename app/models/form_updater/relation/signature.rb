# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Relation::Signature < FormUpdater::Relation
  private

  def relation_type
    ::Signature
  end

  def order
    { name: :asc }
  end

  # Group admins choose the signature of a group; agents only see the active ones.
  def allowed_scope
    return relation_type.all if current_user.permissions?(%w[admin.group admin.channel_email admin.channel_google admin.channel_microsoft365 admin.channel_microsoft_graph])
    return relation_type.where(active: true) if current_user.permissions?('ticket.agent')

    relation_type.none
  end
end
