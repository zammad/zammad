# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6364OrganizationSharingMode, 'upgrade', db_strategy: :reset, type: :db_migration do
  let!(:shared_organization)     { create(:organization) }
  let!(:not_shared_organization) { create(:organization) }
  let!(:overview)                { create(:overview) }

  def upgrade
    [Issue6364OrganizationSharingMode, Issue6364SharingModeConditions, Issue6364RemoveSharedOrganizationAttribute].each do |migration|
      migration.new.then { |instance| instance.suppress_messages { instance.migrate(:up) } }
    end
  end

  # The schema and the data before the upgrade: the flag with its attribute, no sharing mode.
  before do
    add_column :organizations, :shared, :boolean, null: false, default: true
    remove_column :organizations, :sharing_mode
    drop_table :organizations_sharing_roles
    drop_table :organizations_sharing_members
    Organization.reset_column_information

    Organization.where(id: shared_organization.id).update_all(shared: true)
    Organization.where(id: not_shared_organization.id).update_all(shared: false)
    overview.update_columns(condition: { 'organization.shared' => { 'operator' => 'is', 'value' => %w[false] } })

    ObjectManager::Attribute.for_object('Organization').where(name: 'sharing_mode').delete_all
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

  context 'without a custom attribute of the same name' do
    before { upgrade }

    it 'turns the flag into the sharing mode', :aggregate_failures do
      expect(shared_organization.reload.sharing_mode).to eq('everyone')
      expect(not_shared_organization.reload.sharing_mode).to eq('none')
    end

    it 'converts a stored condition' do
      expect(overview.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[none] })
    end

    it 'replaces the old field', :aggregate_failures do
      expect(Organization.column_names).to include('sharing_mode').and(not_include('shared'))
      expect(ObjectManager::Attribute.for_object('Organization').pluck(:name)).to include('sharing_mode').and(not_include('shared'))
    end
  end

  context 'with a custom attribute of the same name and a condition on it' do
    let!(:trigger) { create(:trigger) }

    before do
      add_column :organizations, :sharing_mode, :string, limit: 200, null: true
      Organization.reset_column_information
      Organization.where(id: shared_organization.id).update_all(sharing_mode: 'Gold')
      create(:object_manager_attribute_text, object_name: 'Organization', name: 'sharing_mode', display: 'Support plan')
      trigger.update_columns(condition: { 'organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[Gold] } })

      upgrade
    end

    it 'keeps the condition on the custom attribute', :aggregate_failures do
      expect(trigger.reload.condition).to eq('organization._sharing_mode' => { 'operator' => 'is', 'value' => %w[Gold] })
      expect(Organization.where(id: shared_organization.id).pick(:_sharing_mode)).to eq('Gold')
    end

    it 'converts the condition on the flag' do
      expect(overview.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[none] })
    end
  end
end
