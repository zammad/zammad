# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The mapping itself is covered by spec/models/organization/sharing_spec.rb.
RSpec.describe Service::Organization::SharingChanges do
  subject(:service) { described_class.with_current_user(current_user).execute(organization:, data:) }

  let(:organization)       { create(:organization, sharing_mode: 'per_role', sharing_roles: [create(:role, :customer)]) }
  let(:organization_admin) { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }

  context 'without a current user' do
    it 'raises an error' do
      expect { described_class.execute(organization:, data: {}) }.to raise_error(RuntimeError, %r{Current user is required})
    end
  end

  context 'with an admin of organizations' do
    let(:current_user) { organization_admin }
    let(:data)         { { 'shared' => true } }

    it 'returns the changes, also of the flag that equals the derived one' do
      expect(service).to eq('sharing_mode' => 'everyone')
    end
  end

  context 'with an agent who is no admin of organizations' do
    let(:current_user) { create(:agent) }

    context 'with unchanged values' do
      let(:data) { { 'shared' => true, 'sharing_mode' => 'per_role', 'sharing_role_ids' => organization.sharing_role_ids } }

      it 'returns no changes' do
        expect(service).to eq({})
      end
    end

    context 'with the flag alone that equals the derived one' do
      let(:data) { { shared: 'true' } }

      it 'returns no changes' do
        expect(service).to eq({})
      end
    end

    {
      'the mode'    => { 'sharing_mode' => 'everyone' },
      'the flag'    => { 'shared' => false },
      'the roles'   => { 'sharing_role_ids' => [] },
      'the members' => { 'sharing_member_ids' => [1] },
    }.each do |description, changed|
      context "with a change of #{description}" do
        let(:data) { changed }

        it 'raises an error' do
          expect { service }.to raise_error(Exceptions::Forbidden, 'Ticket sharing can only be changed by users with the admin.organization permission.')
        end
      end
    end
  end
end
