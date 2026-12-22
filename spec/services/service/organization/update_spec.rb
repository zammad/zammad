# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Organization::Update do
  subject(:service) { described_class.with_current_user(current_user).execute(organization:, organization_data:) }

  let(:organization)          { create(:organization, name: 'Old name', sharing_mode: 'none') }
  let(:customer_role)         { create(:role, :customer) }
  let(:member)                { create(:customer, organization:) }
  let(:organization_admin)    { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }
  let(:agent)                 { create(:agent) }

  context 'without a current user' do
    it 'raises an error' do
      expect { described_class.execute(organization:, organization_data: { name: 'New name' }) }
        .to raise_error(RuntimeError, %r{Current user is required})
    end
  end

  shared_examples 'writing the ticket sharing' do
    context 'with the mode' do
      let(:organization_data) { { sharing_mode: 'everyone' } }

      it 'writes it' do
        expect { service }.to change { organization.reload.sharing_mode }.from('none').to('everyone')
      end
    end

    context 'with the mode per role and a role' do
      let(:organization_data) { { sharing_mode: 'per_role', sharing_role_ids: [customer_role.id] } }

      it 'writes both' do
        service

        expect(organization.reload).to have_attributes(sharing_mode: 'per_role', sharing_roles: [customer_role])
      end
    end

    context 'with the mode per member and a member' do
      let(:organization_data) { { 'sharing_mode' => 'per_member', 'sharing_member_ids' => [member.id] } }

      it 'writes both' do
        service

        expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_members: [member])
      end
    end

    context 'without the sharing attributes' do
      let(:organization)      { create(:organization, sharing_mode: 'per_role', sharing_roles: [customer_role]) }
      let(:organization_data) { { name: 'New name' } }

      it 'keeps the mode and the selection', :aggregate_failures do
        service

        expect(organization.reload).to have_attributes(name: 'New name', sharing_mode: 'per_role', sharing_roles: [customer_role])
      end
    end

    context 'with a role that cannot be selected' do
      let(:organization_data) { { name: 'New name', sharing_mode: 'per_role', sharing_role_ids: [create(:role, :agent).id] } }

      it 'raises an error and writes nothing', :aggregate_failures do
        expect { service }.to raise_error(ActiveRecord::RecordInvalid, %r{Only active roles with customer permission})
        expect(organization.reload).to have_attributes(name: 'Old name', sharing_mode: 'none', sharing_roles: [])
      end
    end

    context 'with a user who is no member' do
      let(:organization_data) { { sharing_mode: 'per_member', sharing_member_ids: [create(:customer).id] } }

      it 'raises an error and writes nothing', :aggregate_failures do
        expect { service }.to raise_error(ActiveRecord::RecordInvalid, %r{Only members of the organization})
        expect(organization.reload).to have_attributes(sharing_mode: 'none', sharing_members: [])
      end
    end

    context 'with an unknown role' do
      let(:organization_data) { { sharing_mode: 'per_role', sharing_role_ids: [Role.maximum(:id).to_i + 1] } }

      it 'raises an error' do
        expect { service }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  context 'with an admin of organizations' do
    let(:current_user) { organization_admin }

    include_examples 'writing the ticket sharing'
  end

  context 'with an admin' do
    let(:current_user) { create(:admin) }

    include_examples 'writing the ticket sharing'
  end

  context 'with an agent who is no admin of organizations' do
    let(:current_user) { agent }

    context 'without the sharing attributes' do
      let(:organization_data) { { name: 'New name' } }

      it 'writes the organization' do
        expect { service }.to change { organization.reload.name }.to('New name')
      end
    end

    {
      'the mode'      => -> { { sharing_mode: 'everyone' } },
      'the roles'     => -> { { sharing_role_ids: [] } },
      'the members'   => -> { { 'sharing_member_ids' => [] } },
      'an equal mode' => -> { { sharing_mode: 'none' } },
    }.each do |description, data|
      context "with #{description}" do
        let(:organization_data) { instance_exec(&data).merge(name: 'New name') }

        it 'raises an error and writes nothing', :aggregate_failures do
          expect { service }.to raise_error(Exceptions::Forbidden, 'Ticket sharing can only be changed by users with the admin.organization permission.')
          expect(organization.reload).to have_attributes(name: 'Old name', sharing_mode: 'none')
        end
      end
    end
  end
end
