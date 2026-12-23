# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Updater::Group::Create < FormUpdater::Updater
  include FormUpdater::Concerns::ChecksCoreWorkflow

  core_workflow_screen 'create'
  relation_scope :admin

  def self.required_permissions
    ['admin.group']
  end

  def object_type
    ::Group
  end
end
