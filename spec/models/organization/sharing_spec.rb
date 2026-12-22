# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Organization::Sharing, type: :model do
  let(:organization)  { create(:organization, :sharing_none) }
  let(:customer_role) { create(:role, :customer) }
  let(:member)        { create(:customer, organization: organization) }

  def association_ids_as_admin(organization)
    UserInfo.with_user_id(create(:admin).id) { organization.attributes_with_association_ids }
  end

  def history_entries(organization)
    History.list('Organization', organization.id).map { |entry| entry.slice('type', 'attribute', 'value_to', 'created_by_id') }
  end

  describe 'sharing mode' do
    it 'defaults to none' do
      expect(Organization.create!(name: 'Sharing default', created_by_id: 1, updated_by_id: 1).sharing_mode).to eq('none')
    end

    Organization::SHARING_MODES.each do |mode|
      it "can be saved as #{mode}" do
        expect(create(:organization, sharing_mode: mode).reload.sharing_mode).to eq(mode)
      end
    end

    it 'rejects an unknown mode' do
      expect { create(:organization, sharing_mode: 'some') }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'logs a mode change by the labels of the modes in the history' do
      organization.update!(sharing_mode: 'everyone')

      expect(History.list('Organization', organization.id)).to include(include('type' => 'updated', 'attribute' => 'sharing_mode', 'value_from' => 'None', 'value_to' => 'Everyone'))
    end
  end

  describe 'role selection' do
    let(:organization) { create(:organization, :sharing_per_role) }

    it 'can be saved empty' do
      expect(organization.reload.sharing_roles).to be_empty
    end

    it 'accepts an active role with customer permission' do
      organization.update!(sharing_roles: [customer_role])

      expect(organization.reload.sharing_roles).to eq([customer_role])
    end

    it 'rejects a role without customer permission' do
      expect { organization.update!(sharing_roles: [create(:role, :agent)]) }
        .to raise_error(ActiveRecord::RecordInvalid, %r{Only active roles with customer permission})
    end

    it 'rejects an inactive role' do
      expect { organization.update!(sharing_roles: [create(:role, :customer, active: false)]) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'accepts a role on create' do
      expect(create(:organization, :sharing_per_role, sharing_roles: [customer_role]).reload.sharing_roles).to eq([customer_role])
    end

    it 'keeps a stale role on an unrelated save', :aggregate_failures do
      organization.update!(sharing_roles: [customer_role])
      customer_role.update!(active: false)

      expect { organization.update!(note: 'changed') }.not_to raise_error
      expect(organization.reload.sharing_roles).to eq([customer_role])
    end

    it 'touches the organization' do
      organization.update_column(:updated_at, 1.day.ago)

      expect { organization.sharing_roles << customer_role }.to change { organization.reload.updated_at }
    end

    it 'logs additions and removals with the acting user', :aggregate_failures do
      UserInfo.current_user_id = member.id
      organization.sharing_roles << customer_role
      organization.sharing_roles.delete(customer_role)

      expect(history_entries(organization)).to include(
        { 'type' => 'added', 'attribute' => 'sharing_roles', 'value_to' => customer_role.name, 'created_by_id' => member.id },
        { 'type' => 'removed', 'attribute' => 'sharing_roles', 'value_to' => customer_role.name, 'created_by_id' => member.id },
      )
    ensure
      UserInfo.current_user_id = nil
    end

    it 'removes the selection when the role is deleted', :aggregate_failures do
      organization.update!(sharing_roles: [customer_role])
      association_ids_as_admin(organization)

      customer_role.destroy!

      expect(organization.reload.sharing_role_ids).to be_empty
      expect(association_ids_as_admin(organization)['sharing_role_ids']).to be_empty
    end
  end

  describe 'member selection' do
    let(:organization) { create(:organization, :sharing_per_member) }

    it 'can be saved empty' do
      expect(organization.reload.sharing_members).to be_empty
    end

    it 'accepts a primary member' do
      organization.update!(sharing_members: [member])

      expect(organization.reload.sharing_members).to eq([member])
    end

    it 'accepts a secondary member' do
      secondary_member = create(:customer, organization: create(:organization), organizations: [organization])
      organization.update!(sharing_members: [secondary_member])

      expect(organization.reload.sharing_members).to eq([secondary_member])
    end

    it 'rejects a non-member' do
      expect { organization.update!(sharing_members: [create(:customer)]) }
        .to raise_error(ActiveRecord::RecordInvalid, %r{Only members of the organization})
    end

    it 'accepts members saved in the same request on create' do
      user = create(:customer)

      new_organization = create(:organization, :sharing_per_member, members: [user], sharing_members: [user])

      expect(new_organization.reload.sharing_members).to eq([user])
    end

    it 'rejects a non-member on create' do
      expect { create(:organization, :sharing_per_member, sharing_members: [create(:customer)]) }
        .to raise_error(ActiveRecord::RecordInvalid, %r{Only members of the organization})
    end

    it 'keeps a member who left on an unrelated save', :aggregate_failures do
      organization.update!(sharing_members: [member])
      member.update!(organization: nil)

      expect { organization.update!(note: 'changed') }.not_to raise_error
      expect(organization.reload.sharing_members).to eq([member])
    end

    it 'exports the selection with the association ids' do
      organization.update!(sharing_members: [member])

      expect(association_ids_as_admin(organization)).to include('sharing_member_ids' => [member.id], 'member_ids' => [member.id])
    end

    it 'logs additions in the history' do
      organization.sharing_members << member

      expect(history_entries(organization)).to include(include('type' => 'added', 'attribute' => 'sharing_members', 'value_to' => member.fullname))
    end

    it 'removes the selection when the user is deleted', :aggregate_failures do
      organization.update!(sharing_members: [member])
      association_ids_as_admin(organization)

      member.destroy!

      expect(organization.reload.sharing_member_ids).to be_empty
      expect(association_ids_as_admin(organization)['sharing_member_ids']).to be_empty
    end

    # A member's own deletion changes the organization through the membership already.
    it 'changes the organization when a selected user who left it is deleted' do
      organization.update!(sharing_members: [member])
      member.update!(organization: nil)

      travel 1.minute

      expect { User.find(member.id).destroy! }.to change { organization.reload.updated_at }
    end
  end

  describe 'switching the mode' do
    it 'clears the role selection', :aggregate_failures do
      organization = create(:organization, :sharing_per_role, sharing_roles: [customer_role])

      organization.update!(sharing_mode: 'per_member')

      expect(organization.reload.sharing_roles).to be_empty
      expect(history_entries(organization)).to include(include('type' => 'removed', 'attribute' => 'sharing_roles'))
    end

    it 'clears the member selection' do
      organization = create(:organization, :sharing_per_member)
      organization.update!(sharing_members: [create(:customer, organization: organization)])

      organization.update!(sharing_mode: 'everyone')

      expect(organization.reload.sharing_members).to be_empty
    end

    it 'drops a selection of the other mode on create' do
      expect(create(:organization, :sharing_everyone, sharing_roles: [customer_role]).reload.sharing_roles).to be_empty
    end

    it 'drops an ineligible selection of the other mode on create' do
      expect { create(:organization, :sharing_none, sharing_members: [create(:customer)]) }.not_to raise_error
    end

    it 'drops a selection of the other mode on update without a trace', :aggregate_failures do
      organization = create(:organization, :sharing_everyone)

      expect { organization.update!(sharing_roles: [create(:role, :agent)]) }.not_to raise_error
      expect(organization.reload.sharing_roles).to be_empty
      expect(history_entries(organization)).to not_include(include('attribute' => 'sharing_roles'))
    end

    it 'applies a selection assigned before the mode in the same update' do
      organization = create(:organization, :sharing_everyone)

      organization.update!(sharing_roles: [customer_role], sharing_mode: 'per_role')

      expect(organization.reload.sharing_roles).to eq([customer_role])
    end

    it 'accepts a member added in the same update' do
      organization = create(:organization, :sharing_per_member)
      user         = create(:customer)

      organization.update!(sharing_member_ids: [user.id], secondary_member_ids: [user.id])

      expect(organization.reload.sharing_members).to eq([user])
    end
  end

  describe 'saved changes' do
    it 'keeps the mode change when a selection is applied' do
      organization.update!(sharing_mode: 'per_role', sharing_roles: [customer_role])

      expect(organization.saved_change_to_sharing_mode?).to be(true)
    end

    it 'changes the record for a selection alone' do
      organization = create(:organization, :sharing_per_role)
      organization.update_column(:updated_at, 1.day.ago)

      expect { organization.update!(sharing_roles: [customer_role]) }.to change { organization.reload.updated_at }
    end
  end

  describe 'saving other attributes' do
    it 'does not touch the selections' do
      organization = create(:organization, :sharing_everyone)
      queries      = []
      callback     = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('organizations_sharing_') }

      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
        organization.update!(name: 'Renamed')
      end

      expect(queries).to be_empty
    end
  end

  describe 'the member selection in the attributes' do
    def selection_queries(user, organization)
      queries  = []
      callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('organizations_sharing_members') }

      fresh = Organization.find(organization.id)

      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
        UserInfo.with_user_id(user.id) { fresh.attributes_with_association_ids }
      end

      queries
    end

    let(:organization) { create(:organization, :sharing_per_member) }
    let(:member)       { create(:customer, organization:) }

    before { organization.update!(sharing_members: [member]) }

    it 'is read for an admin of organizations' do
      expect(association_ids_as_admin(organization)['sharing_member_ids']).to eq([member.id])
    end

    it 'is not read for an agent, who does not get it' do
      expect(selection_queries(create(:agent), organization)).to be_empty
    end

    it 'is not read in a mode that keeps no selection', :aggregate_failures do
      organization.update!(sharing_mode: 'everyone')

      expect(selection_queries(create(:admin), organization)).to be_empty
      expect(association_ids_as_admin(organization)['sharing_member_ids']).to eq([])
    end
  end

  describe '#reload' do
    it 'discards a selection of a failed save' do
      organization = create(:organization, :sharing_per_role)
      organization.assign_attributes(sharing_roles: [customer_role], name: '')
      organization.save

      organization.reload.update!(note: 'unrelated')

      expect(organization.reload.sharing_roles).to be_empty
    end
  end

  describe '#sharing_role_candidates' do
    it 'lists active roles with customer permission only', :aggregate_failures do
      agent_role    = create(:role, :agent)
      inactive_role = create(:role, :customer, active: false)

      expect(organization.sharing_role_candidates).to include(customer_role)
      expect(organization.sharing_role_candidates).not_to include(agent_role, inactive_role)
    end
  end

  describe '#sharing_role_member_counts' do
    it 'counts primary and secondary members holding each role' do
      create(:customer, organization: organization, roles: [customer_role])
      create(:customer, organization: create(:organization), organizations: [organization], roles: [customer_role])
      create(:customer, roles: [customer_role])

      expect(organization.sharing_role_member_counts).to include(customer_role.id => 2)
    end

    it 'is empty for a new organization' do
      expect(build(:organization).sharing_role_member_counts).to eq({})
    end
  end

  describe '#sharing_member_candidates' do
    it 'lists the members of the organization' do
      other_user = create(:customer)

      expect(organization.sharing_member_candidates).to include(member).and(not_include(other_user))
    end
  end

  describe '#shared?' do
    it 'derives the flag from the mode', :aggregate_failures do
      expect(build(:organization, sharing_mode: 'none')).not_to be_shared
      expect(build(:organization, sharing_mode: 'per_role')).to be_shared
      expect(build(:organization, sharing_mode: 'everyone')).to be_shared
    end
  end

  describe '.sharing_changes' do
    let(:organization) { create(:organization, sharing_mode: 'per_role', sharing_roles: [customer_role]) }

    def changes(data, record = organization)
      Organization.sharing_changes(record, data)
    end

    it 'takes a changed mode' do
      expect(changes('sharing_mode' => 'everyone')).to eq('sharing_mode' => 'everyone')
    end

    it 'skips an unchanged mode and selection' do
      expect(changes(sharing_mode: 'per_role', sharing_role_ids: [customer_role.id.to_s])).to eq({})
    end

    it 'takes a changed selection' do
      expect(changes(sharing_role_ids: [])).to eq('sharing_role_ids' => [])
    end

    it 'takes the member selection' do
      expect(changes(sharing_member_ids: [member.id])).to eq('sharing_member_ids' => [member.id])
    end

    it 'prefers the mode over the flag' do
      expect(changes(sharing_mode: 'per_member', shared: false)).to eq('sharing_mode' => 'per_member')
    end

    it 'falls back to the flag for a blank mode' do
      expect(changes(sharing_mode: '', shared: false)).to eq('sharing_mode' => 'none')
    end

    {
      'true on a mode with sharing'  => ['per_role', true, { 'sharing_mode' => 'everyone' }],
      'false on a mode with sharing' => ['per_role', 'false', { 'sharing_mode' => 'none' }],
      'true on the mode none'        => ['none', 'true', { 'sharing_mode' => 'everyone' }],
      'false on the mode none'       => ['none', false, {}],
      'a blank value on any mode'    => ['everyone', '', {}],
    }.each do |description, (mode, shared, expected)|
      it "maps the flag #{description}" do
        expect(changes({ shared: }, create(:organization, sharing_mode: mode))).to eq(expected)
      end
    end

    it 'compares a new organization with the mode none and no selection', :aggregate_failures do
      expect(changes({ shared: false, sharing_role_ids: [] }, Organization.new)).to eq({})
      expect(changes({ shared: true }, Organization.new)).to eq('sharing_mode' => 'everyone')
    end

    it 'rejects a selection that is no list of ids' do
      expect { changes(sharing_role_ids: { 'id' => 1 }) }.to raise_error(Exceptions::UnprocessableContent, %r{Invalid value for param 'sharing_role_ids'})
    end

    it 'ignores selections by name' do
      expect(changes(sharing_roles: ['Customer'], sharing_members: [member.login])).to eq({})
    end
  end
end
