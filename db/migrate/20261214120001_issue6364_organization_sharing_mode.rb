# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6364OrganizationSharingMode < ActiveRecord::Migration[8.1]
  SHARING_MODE_OPTIONS = {
    none:       'None',
    per_role:   'Per role',
    per_member: 'Per member',
    everyone:   'Everyone',
  }.freeze

  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    rename_custom_sharing_mode_attribute
    add_sharing_mode_column
    create_selection_tables
    migrate_shared_values
    create_object_manager_attribute
  end

  private

  # The name was free for custom attributes until now. Its own attribute, internal, stays where it is.
  def rename_custom_sharing_mode_attribute
    return if !ObjectManager::Attribute.get(object: 'Organization', name: 'sharing_mode')&.editable?

    MigrationHelper.rename_custom_object_attribute('Organization', 'sharing_mode')
  end

  def add_sharing_mode_column
    if !column_exists?(:organizations, :sharing_mode)
      add_column :organizations, :sharing_mode, :string, limit: 50, null: false, default: 'none'
    end

    Organization.reset_column_information
  end

  def create_selection_tables
    create_selection_table(:organizations_sharing_roles, :role)
    create_selection_table(:organizations_sharing_members, :user)
  end

  def create_selection_table(table, reference)
    return if table_exists?(table)

    create_table table, id: false do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false, type: :integer
      t.references reference,     null: false, foreign_key: { on_delete: :cascade }, index: true, type: :integer
    end
    add_index table, [:organization_id, :"#{reference}_id"], unique: true, name: "index_#{table}_on_org_id_and_#{reference}_id"
  end

  def migrate_shared_values
    Organization.where(shared: true).update_all(sharing_mode: 'everyone') # rubocop:disable Rails/SkipsModelValidations
    Organization.where(shared: false).update_all(sharing_mode: 'none') # rubocop:disable Rails/SkipsModelValidations
  end

  def create_object_manager_attribute
    ObjectManager::Attribute.add(
      force:         true,
      object:        'Organization',
      name:          'sharing_mode',
      display:       'Ticket sharing',
      data_type:     'select',
      data_option:   {
        default:            'none',
        options:            SHARING_MODE_OPTIONS,
        historical_options: SHARING_MODE_OPTIONS,
        nulloption:         false,
        null:               false,
        note:               'Which users of the organization can see and update the tickets of its other members.',
        item_class:         'formGroup--halfSize',
        translate:          true,
        permission:         ['admin.organization'],
      },
      editable:      false,
      internal:      true,
      active:        true,
      screens:       {
        edit:   {
          '-all-' => {
            null: false,
          },
        },
        create: {
          '-all-' => {
            null: false,
          },
        },
        view:   {
          'admin.organization' => {
            shown: true,
          },
        },
      },
      to_create:     false,
      to_migrate:    false,
      to_delete:     false,
      position:      1401,
      created_by_id: 1,
      updated_by_id: 1,
    )
  end
end
