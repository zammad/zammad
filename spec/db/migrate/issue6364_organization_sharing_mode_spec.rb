# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6364OrganizationSharingMode, db_strategy: :reset, type: :db_migration do
  let(:shared_organization)     { create(:organization, sharing_mode: 'none') }
  let(:not_shared_organization) { create(:organization, sharing_mode: 'everyone') }

  # The column this migration reads is removed by a later one.
  before do
    add_column :organizations, :shared, :boolean, null: false, default: true
    Organization.reset_column_information

    shared_organization.update_columns(shared: true)
    not_shared_organization.update_columns(shared: false)

    ObjectManager::Attribute.for_object('Organization').where(name: 'sharing_mode').delete_all
  end

  context 'without an attribute of the same name' do
    before { migrate }

    it 'turns a shared organization into everyone' do
      expect(shared_organization.reload.sharing_mode).to eq('everyone')
    end

    it 'turns an organization that was not shared into none' do
      expect(not_shared_organization.reload.sharing_mode).to eq('none')
    end

    it 'adds the attribute' do
      expect(ObjectManager::Attribute.get(object: 'Organization', name: 'sharing_mode'))
        .to have_attributes(data_type: 'select', data_option: include(default: 'none', permission: ['admin.organization']))
    end

    it 'shows the attribute to admins of organizations on the view screen' do
      expect(ObjectManager::Attribute.get(object: 'Organization', name: 'sharing_mode').screens)
        .to include('view' => { 'admin.organization' => { 'shown' => true } })
    end
  end

  context 'with a custom attribute of the same name' do
    before do
      remove_column :organizations, :sharing_mode
      add_column :organizations, :sharing_mode, :string, limit: 200, null: true
      Organization.reset_column_information
      Organization.where(id: shared_organization.id).update_all(sharing_mode: 'Gold')

      create(:object_manager_attribute_text, object_name: 'Organization', name: 'sharing_mode', display: 'Support plan')

      migrate
    end

    it 'keeps the custom attribute and its values under another name', :aggregate_failures do
      expect(ObjectManager::Attribute.get(object: 'Organization', name: '_sharing_mode')).to have_attributes(display: 'Support plan', editable: true)
      expect(Organization.where(id: shared_organization.id).pick(:_sharing_mode)).to eq('Gold')
    end

    it 'adds its own attribute and migrates the flag', :aggregate_failures do
      expect(ObjectManager::Attribute.get(object: 'Organization', name: 'sharing_mode')).to have_attributes(data_type: 'select', editable: false)
      expect(shared_organization.reload.sharing_mode).to eq('everyone')
    end
  end
end
