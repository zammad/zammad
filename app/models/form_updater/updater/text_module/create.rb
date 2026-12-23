# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Updater::TextModule::Create < FormUpdater::Updater
  relation_scope :admin
  relation_field :group_ids, relation: 'Group'

  def self.required_permissions
    ['admin.text_module']
  end

  def object_type
    ::TextModule
  end
end
