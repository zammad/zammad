# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6364RemoveSharedOrganizationAttribute < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    # Deleted without its callbacks: an internal attribute refuses to be destroyed.
    ObjectManager::Attribute.for_object('Organization').where(name: 'shared').delete_all

    remove_column :organizations, :shared if column_exists?(:organizations, :shared)

    Organization.reset_column_information
  end
end
