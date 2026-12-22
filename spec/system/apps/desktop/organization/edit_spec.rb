# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Organization > Edit', app: :desktop_view, type: :playwright do
  let(:organization) { create(:organization, :sharing_per_role) }

  def open_edit_flyout
    open_desktop("/organizations/#{organization.id}")

    # The compact top bar waits out of view for the page to scroll; the full one comes after it.
    main_content.get_by_role('button', name: 'Additional actions', exact: true).last.click
    page.get_by_role('region', name: 'Additional actions', exact: true).get_by_role('button', name: 'Edit', exact: true).click

    expect(flyout('Edit organization')).to be_visible
    flyout('Edit organization')
  end

  def save(edit_flyout)
    edit_flyout.get_by_role('button', name: 'Update', exact: true).click

    expect(edit_flyout).to have_count(0)
  end

  context 'with an admin of organizations', authenticated_as: :admin do
    let(:admin)         { create(:admin) }
    let(:customer_role) { Role.find_by(name: 'Customer') }
    let(:team_lead)     { create(:role, name: 'Customer team lead', permission_names: %w[ticket.customer]) }
    let(:customer)      { create(:customer, firstname: 'Nicole', lastname: 'Braun', organization:, role_ids: [customer_role.id, team_lead.id]) }
    let(:non_member)    { create(:customer, firstname: 'Nicole', lastname: 'Outsider') }

    before do
      customer && non_member
      organization.update!(sharing_role_ids: [customer_role.id])
    end

    it 'adds and removes the roles of the ticket sharing, shown with their member counts' do
      edit_flyout = open_edit_flyout

      expect(selected_options('Shared with roles', within: edit_flyout)).to have_text(['Customer (1)'])
      expect(edit_flyout).to not_contain_text('Shared with members')

      add_to_selection_list('Shared with roles', 'Customer team lead (1)', add: 'Add role', within: edit_flyout) do |menu|
        expect(menu.get_by_role('option', name: 'Customer team lead', exact: false)).to have_text('Customer team lead (1)')
      end
      remove_from_selection_list('Shared with roles', 'Customer (1)', remove: 'Remove role', within: edit_flyout)

      expect(selected_options('Shared with roles', within: edit_flyout)).to have_text(['Customer team lead (1)'])

      save(edit_flyout)

      expect(organization.reload.sharing_role_ids).to eq([team_lead.id])
    end

    it 'adds the members of the ticket sharing, found among the members of the organization' do
      edit_flyout = open_edit_flyout

      select_option('Ticket sharing', 'Per member', within: edit_flyout)

      expect(edit_flyout).to not_contain_text('Shared with roles')

      add_to_selection_list('Shared with members', %r{Nicole Braun}, add: 'Add member', query: 'Nicole', within: edit_flyout) do |menu|
        expect(menu.get_by_role('option', name: %r{Nicole Braun})).to be_visible
        expect(menu.get_by_role('option', name: %r{Nicole Outsider})).to have_count(0)
      end

      expect(selected_options('Shared with members', within: edit_flyout)).to contain_text(['Nicole Braun'])

      save(edit_flyout)

      expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_member_ids: [customer.id])
    end

    context 'with 200 selected members' do
      let(:organization) { create(:organization, :sharing_per_member) }
      let(:members)      { create_list(:customer, 200, organization:) }

      before do
        organization.update!(sharing_member_ids: members.map(&:id))
      end

      it 'lists them, finds one by its name and removes it' do
        edit_flyout = open_edit_flyout

        expect(edit_flyout.get_by_role('list', name: 'Shared with members Selected 200')).to be_visible

        edit_flyout.get_by_role('button', name: 'apply filter', exact: true).click
        edit_flyout.get_by_role('searchbox', name: 'Filter selected entries', exact: true).fill(members.last.fullname)

        expect(selected_options('Shared with members', within: edit_flyout)).to contain_text([members.last.fullname])

        remove_from_selection_list('Shared with members', members.last.fullname, remove: 'Remove member', within: edit_flyout)
        save(edit_flyout)

        expect(organization.reload.sharing_member_ids).to match_array(members[..-2].map(&:id))
      end
    end
  end

  context 'with an agent without the permission to administrate organizations', authenticated_as: :agent do
    let(:agent) { create(:agent) }

    it 'shows neither the sharing mode nor its pickers' do
      edit_flyout = open_edit_flyout

      expect(edit_flyout.get_by_label('Name', exact: true)).to be_visible
      expect(edit_flyout).to not_contain_text('Ticket sharing')
      expect(edit_flyout).to not_contain_text('Shared with roles')
      expect(edit_flyout).to not_contain_text('Shared with members')
    end
  end
end
