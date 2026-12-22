# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

require 'system/apps/mobile_old/examples/core_workflow_examples'

RSpec.describe 'Mobile > Organization > Can edit organization', app: :mobile, type: :system do
  let(:organization)        { create(:organization, domain: 'domain.com', note: '') }
  let(:user)                { create(:customer, organization: organization) }
  let(:group)               { create(:group) }
  let(:agent)               { create(:agent, groups: [group]) }

  def open_organization
    visit "/organizations/#{organization.id}"
    wait_for_gql('shared/entities/organization/graphql/queries/organization.graphql')
  end

  def save_organization(form_updater_call_number = 2)
    wait_for_form_updater(form_updater_call_number)
    click('button:not(disabled)', text: 'Save')
  end

  context 'when visiting as agent', authenticated_as: :agent do
    it 'can edit organization' do
      open_organization

      click('button', text: 'Edit')
      wait_for_form_to_settle('organization-edit')

      within('#dialog-organization-edit') do
        within_form do
          find_editor('Note').type('edit field')
        end

        save_organization
      end

      wait_for_gql('shared/entities/organization/graphql/mutations/update.graphql')

      organization.reload

      expect(organization.note).to eq('<p dir="auto">edit field</p>')
    end

    it 'can edit organization with object atrributes', db_strategy: :reset do
      screens = { edit: { 'ticket.agent': { shown: true, required: false } } }
      attribute = create_attribute(
        :object_manager_attribute_text,
        object_name: 'Organization',
        display:     'Custom Text',
        screens:     screens
      )

      open_organization

      click('button', text: 'Edit')
      wait_for_form_to_settle('organization-edit')

      within('#dialog-organization-edit') do
        find_input('Name').clear # coalesces into the same debounced commit as the following `type`, so no separate form updater call is triggered

        within_form(form_updater_gql_number: 1) do
          find_input('Name').type('new name')
          find_input('Custom Text').type('some text')
        end

        click('button:not(disabled)', text: 'Save')
      end

      wait_for_gql('shared/entities/organization/graphql/mutations/update.graphql')

      organization.reload
      expect(organization.name).to eq('new name')
      expect(organization[attribute.name]).to eq('some text')
    end
  end

  context 'when visiting as admin of organizations', authenticated_as: :admin do
    let(:organization)  { create(:organization, :sharing_per_role) }
    let(:admin)         { create(:admin) }
    let(:team_lead)     { create(:role, name: 'Customer team lead', permission_names: %w[ticket.customer]) }
    let(:customer)      { create(:customer, firstname: 'Nicole', lastname: 'Braun', organization:, role_ids: [Role.find_by(name: 'Customer').id, team_lead.id]) }
    let(:non_member)    { create(:customer, firstname: 'Nicole', lastname: 'Outsider') }

    before { customer && non_member }

    it 'saves the roles selected for ticket sharing' do
      open_organization

      click('button', text: 'Edit')
      wait_for_form_to_settle('organization-edit')

      expect(page).to have_no_text('Shared with members')

      # The helper closes the select with Escape, whose keyup also closes the edit dialog behind it.
      find_select('Shared with roles').element.click
      wait_for_test_flag('common-select.opened')
      find('#common-select [role="option"]', text: 'Customer team lead (1)').click
      find('[data-test-id="dialog-overlay"]').click(x: 5, y: 5, offset: :top_left)
      wait_for_test_flag('common-select.closed')

      save_organization

      wait_for_gql('shared/entities/organization/graphql/mutations/update.graphql')

      expect(organization.reload.sharing_role_ids).to eq([team_lead.id])
    end

    it 'saves the members selected for ticket sharing, found among the members of the organization' do
      open_organization

      click('button', text: 'Edit')
      wait_for_form_to_settle('organization-edit')

      within_form(form_updater_gql_number: 1) do
        find_select('Ticket sharing').select_option('Per member')
      end

      expect(page).to have_no_text('Shared with roles')

      find_autocomplete('Shared with members').element.click
      find('[role="searchbox"]').fill_in with: 'Nicole'
      wait_for_gql('shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.graphql')

      expect(page).to have_css('[role="option"]', text: customer.fullname).and have_no_css('[role="option"]', text: non_member.fullname)

      find('[role="option"]', text: customer.fullname).click
      send_keys(:escape)

      save_organization(3)

      wait_for_gql('shared/entities/organization/graphql/mutations/update.graphql')

      expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_member_ids: [customer.id])
    end
  end

  context 'when visiting as agent without the permission to administrate organizations', authenticated_as: :agent do
    let(:organization) { create(:organization, :sharing_per_role) }

    it 'shows no ticket sharing picker' do
      open_organization

      click('button', text: 'Edit')
      wait_for_form_to_settle('organization-edit')

      within('#dialog-organization-edit') do
        expect(page).to have_text('Note').and have_no_text('Ticket sharing').and have_no_text('Shared with roles').and have_no_text('Shared with members')
      end
    end
  end

  describe 'Core Workflow' do
    include_examples 'mobile app: core workflow' do
      let(:object_name)             { 'Organization' }
      let(:form_updater_gql_number) { 1 }
      let(:before_it) do
        lambda {
          open_organization

          click('button', text: 'Edit')
          wait_for_form_to_settle('organization-edit')
        }
      end
    end
  end
end
