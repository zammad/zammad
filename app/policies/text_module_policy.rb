# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class TextModulePolicy < ApplicationPolicy

  def show?
    return true if admin?
    return false if !user.permissions?('ticket.agent')

    if record.group_ids.any?
      return record.group_ids.intersect?(user.group_ids_access('read'))
    end

    true
  end

  def create?
    admin?
  end

  def update?
    admin?
  end

  def destroy?
    admin?
  end

  private

  def admin?
    user.permissions?('admin.text_module')
  end
end
