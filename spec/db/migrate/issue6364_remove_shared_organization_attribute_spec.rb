# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6364RemoveSharedOrganizationAttribute, db_strategy: :reset, type: :db_migration do
  let!(:organization) { create(:organization, sharing_mode: 'per_role') }

  before do
    add_column :organizations, :shared, :boolean, null: false, default: true
    Organization.reset_column_information

    ObjectManager::Attribute.add(
      force:         true,
      object:        'Organization',
      name:          'shared',
      display:       'Shared organization',
      data_type:     'boolean',
      data_option:   { null: true, default: true, options: { 'true' => 'yes', 'false' => 'no' }, permission: ['admin.organization'] },
      editable:      false,
      internal:      true,
      active:        true,
      screens:       { edit: { '-all-' => { null: false } } },
      to_create:     false,
      to_migrate:    false,
      to_delete:     false,
      position:      1400,
      created_by_id: 1,
      updated_by_id: 1,
    )
  end

  it 'removes the attribute and the column and keeps the mode', :aggregate_failures do
    expect { migrate }
      .to change { ObjectManager::Attribute.for_object('Organization').exists?(name: 'shared') }.to(false)
      .and change { Organization.column_names.include?('shared') }.from(true).to(false)
    expect(organization.reload.sharing_mode).to eq('per_role')
  end
end
