# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Organization::SharingGrants, type: :model do
  describe '.ticket_sharing_organization_ids' do
    subject(:granted_ids) { Organization.ticket_sharing_organization_ids(customer) }

    let(:customer_role) { create(:role, :customer) }
    let(:organization)  { create(:organization, sharing_mode: mode) }

    shared_examples 'granting' do
      it 'lists the organization' do
        expect(granted_ids).to eq([organization.id])
      end
    end

    shared_examples 'granting nothing' do
      it 'lists no organization' do
        expect(granted_ids).to be_empty
      end
    end

    shared_examples 'deciding by the mode and the selection' do
      context 'with mode none' do
        let(:mode) { 'none' }

        include_examples 'granting nothing'
      end

      context 'with mode everyone' do
        let(:mode) { 'everyone' }

        include_examples 'granting'
      end

      context 'with mode per role' do
        let(:mode) { 'per_role' }

        context 'when the customer holds a selected role' do
          before do
            customer.roles << customer_role
            organization.update!(sharing_roles: [customer_role])
          end

          include_examples 'granting'

          context 'when the role was deactivated since' do
            before { customer_role.update!(active: false) }

            include_examples 'granting nothing'
          end

          context 'when the role lost the customer permission since' do
            before { customer_role.update!(permissions: Permission.where(name: 'user_preferences')) }

            include_examples 'granting nothing'
          end
        end

        context 'when the customer holds no selected role' do
          before { organization.update!(sharing_roles: [customer_role]) }

          include_examples 'granting nothing'
        end

        context 'with an empty selection' do
          include_examples 'granting nothing'
        end
      end

      context 'with mode per member' do
        let(:mode) { 'per_member' }

        context 'when the customer is selected' do
          before { organization.update!(sharing_members: [customer]) }

          include_examples 'granting'

          context 'when the customer left the organization since' do
            before { leave_organization }

            include_examples 'granting nothing'
          end
        end

        context 'when another member is selected' do
          before { organization.update!(sharing_members: [create(:customer, organization: organization)]) }

          include_examples 'granting nothing'
        end

        context 'with an empty selection' do
          include_examples 'granting nothing'
        end
      end
    end

    context 'with a primary member' do
      let(:customer) { create(:customer, organization: organization) }

      def leave_organization
        customer.update!(organization: nil)
      end

      include_examples 'deciding by the mode and the selection'
    end

    context 'with a secondary member' do
      let(:customer) { create(:customer, organization: create(:organization, sharing_mode: 'none'), organizations: [organization]) }

      def leave_organization
        customer.update!(organizations: [])
      end

      include_examples 'deciding by the mode and the selection'
    end

    context 'with a user of another organization' do
      let(:mode)     { 'everyone' }
      let(:customer) { create(:customer, organization: create(:organization, sharing_mode: 'none')) }

      before { organization }

      include_examples 'granting nothing'
    end

    context 'with an organization of others that shares with the role of the user' do
      let(:mode)     { 'per_role' }
      let(:customer) { create(:customer, organization: create(:organization, :sharing_per_role, sharing_roles: [customer_role]), roles: [customer_role]) }

      before { organization.update!(sharing_roles: [customer_role]) }

      it 'lists the organization of the user only' do
        expect(granted_ids).to eq([customer.organization_id])
      end
    end

    context 'with a user without organization' do
      let(:customer) { create(:customer) }

      include_examples 'granting nothing'
    end

    context 'when looked up again in the same request' do
      let(:mode)     { 'everyone' }
      let(:customer) { create(:customer, organization: organization) }

      before { granted_ids }

      it 'reuses the grants' do
        queries  = []
        callback = ->(*, payload) { queries << payload[:sql] }

        ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
          Organization.ticket_sharing_organization_ids(customer)
        end

        expect(queries).to be_empty
      end

      it 'looks them up anew once a change is committed' do
        organization.update!(sharing_mode: 'none')

        expect(Organization.ticket_sharing_organization_ids(customer)).to be_empty
      end
    end
  end
end
