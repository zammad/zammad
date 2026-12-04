# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Change customer', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent)           { create(:agent, groups: [group]) }
  let(:group)           { create(:group) }
  let(:ticket)          { create(:ticket, group:) }
  let(:other_customer)  { create(:customer) }

  let(:change_customer) { flyout('Change customer') }
  let(:create_customer) { flyout('Create new customer') }

  before do
    other_customer
    open_desktop_ticket(ticket)
    open_change_customer
  end

  def open_change_customer
    content_sidebar.get_by_role('button', name: 'Action menu button').click
    page.get_by_role('menuitem', name: 'Change customer').click
    wait_for_form_to_settle(change_customer.locator('form').get_attribute('id'))
  end

  def open_create_customer
    change_customer.get_by_role('link', name: 'Create new customer').click
    expect(change_customer).to be_hidden
    # The form focuses its first field once it is complete. Leaving earlier, before its note editor
    #   is mounted, would not cover an editor that takes Escape for itself.
    expect(create_customer.get_by_label('First name', exact: true)).to be_focused
  end

  def leave_create_customer(how)
    case how
    when :cancel
      create_customer.get_by_role('button', name: 'Cancel & go back').click
    when :close_button
      create_customer.get_by_role('button', name: 'Close side panel').click
    when :escape
      page.keyboard.press('Escape')
    when :backdrop
      # The backdrop covers the content left of the flyout, not the navigation.
      page.mouse.click(create_customer.bounding_box['x'] - 100, page.viewport_size[:height] / 2)
    end
  end

  def fill_new_customer(email: Faker::Internet.unique.email)
    fill_field('First name', 'Nova', within: create_customer)
    fill_field('Last name', 'Customer', within: create_customer)
    fill_field('Email', email, within: create_customer)
  end

  %i[cancel close_button escape backdrop].each do |how|
    it "returns with the earlier customer when leaving via #{how}" do
      search_for_option('Customer', other_customer.email, option: other_customer.fullname, within: change_customer)

      open_create_customer
      leave_create_customer(how)

      expect(create_customer).to be_hidden
      expect(selected_options('Customer', within: change_customer)).to have_text(other_customer.fullname)
    end
  end

  context 'when opened from the customer sidebar' do
    def open_change_customer
      page.get_by_role('button', name: 'Customer', exact: true).click
      super
    end

    it 'returns with the earlier customer' do
      open_create_customer
      leave_create_customer(:cancel)

      expect(selected_options('Customer', within: change_customer)).to have_text(ticket.customer.fullname)
    end
  end

  context 'when the new customer form was changed' do
    before do
      open_create_customer
      # Cancel immediately, while FormKit may still be committing the keystroke.
      create_customer.get_by_label('First name', exact: true).fill('Nova')
      create_customer.get_by_role('button', name: 'Cancel & go back').click
    end

    let(:confirmation) { page.get_by_role('dialog', name: 'Unsaved changes') }

    it 'returns after the changes were discarded' do
      confirmation.get_by_role('button', name: 'Discard changes').click

      expect(create_customer).to be_hidden
      expect(selected_options('Customer', within: change_customer)).to have_text(ticket.customer.fullname)
    end

    it 'stays when the confirmation is cancelled' do
      confirmation.get_by_role('button', name: 'Cancel & go back').click

      expect(confirmation).to be_hidden
      expect(create_customer).to be_visible
      expect(change_customer).to be_hidden
    end
  end

  it 'selects the created customer, and changes the ticket only on update' do
    original_customer = ticket.customer

    open_create_customer
    fill_new_customer
    create_customer.get_by_role('button', name: 'Create', exact: true).click

    expect(create_customer).to be_hidden
    expect(selected_options('Customer', within: change_customer)).to have_text('Nova Customer')
    expect(ticket.reload.customer).to eq(original_customer)

    change_customer.get_by_role('button', name: 'Update', exact: true).click

    expect(change_customer).to be_hidden
    wait_until('Ticket customer not changed') { ticket.reload.customer.fullname == 'Nova Customer' }
  end

  it 'keeps the new customer form open when the creation fails' do
    open_create_customer
    fill_new_customer(email: other_customer.email)
    create_customer.get_by_role('button', name: 'Create', exact: true).click

    expect(create_customer).to contain_text("Email address '#{other_customer.email}' is already used for another user.")
    expect(create_customer).to be_visible
    expect(change_customer).to be_hidden
  end

  context 'when switching to another ticket while the new customer is being created' do
    let(:other_ticket) { create(:ticket, group:, title: 'Other ticket') }

    # Holds the creation back until the test lets it through.
    def hold_user_add_request
      held_requests = Queue.new

      page.route('**/graphql', lambda do |route, request|
        next route.fallback if request.post_data.to_s.exclude?('userAdd')

        held_requests << route
      end)

      held_requests
    end

    it 'returns to "Change customer" with the created customer on the first ticket, leaving Escape to the flyout of the second' do
      open_desktop_ticket(other_ticket)
      open_desktop_ticket(ticket)
      open_change_customer

      open_create_customer
      fill_new_customer
      held_requests = hold_user_add_request
      create_customer.get_by_role('button', name: 'Create', exact: true).click
      held_request = held_requests.pop(timeout: PLAYWRIGHT_TIMEOUT)

      main_sidebar.get_by_role('link', name: other_ticket.title).click
      expect(create_customer).to be_hidden

      open_change_customer
      open_create_customer
      fill_field('First name', 'Draft', within: create_customer)

      held_request.continue
      # The app, not only the server, has to be done with the creation while the other ticket is shown.
      wait_for_mutation('userAdd')

      # The first ticket's flyout closing must leave Escape working for the one shown.
      page.keyboard.press('Escape')
      page.get_by_role('dialog', name: 'Unsaved changes').get_by_role('button', name: 'Discard changes').click
      expect(selected_options('Customer', within: change_customer)).to have_text(other_ticket.customer.fullname)

      main_sidebar.get_by_role('link', name: ticket.title).click

      expect(selected_options('Customer', within: change_customer)).to have_text('Nova Customer')
      expect(create_customer).to be_hidden
    end
  end

  context 'when the customer has secondary organizations' do
    let(:primary_organization)   { create(:organization) }
    let(:secondary_organization) { create(:organization) }
    let(:other_customer)         { create(:customer, organization: primary_organization, organizations: [secondary_organization]) }

    it 'keeps the picked organization after a cancelled creation' do
      search_for_option('Customer', other_customer.email, option: other_customer.fullname, within: change_customer)
      search_for_option('Organization', secondary_organization.name, within: change_customer)

      open_create_customer
      leave_create_customer(:cancel)

      expect(selected_options('Customer', within: change_customer)).to have_text(other_customer.fullname)
      expect(selected_options('Organization', within: change_customer)).to have_text(secondary_organization.name)
    end

    it 'keeps a cleared organization cleared after a cancelled creation' do
      search_for_option('Customer', other_customer.email, option: other_customer.fullname, within: change_customer)
      field('Organization', within: change_customer).get_by_role('button', name: 'Clear selection').click
      expect(selected_options('Organization', within: change_customer)).to have_count(0)

      open_create_customer
      leave_create_customer(:cancel)

      expect(selected_options('Customer', within: change_customer)).to have_text(other_customer.fullname)
      expect(selected_options('Organization', within: change_customer)).to have_count(0)
    end
  end
end
