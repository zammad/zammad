# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Edit', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent)   { create(:agent, password: 'test', groups: [group]) }
  let(:group)   { create(:group) }
  let(:article) { create(:ticket_article, :inbound_email, ticket: ticket) }
  let(:ticket)  { create(:ticket, group:, title: 'Test initial') }

  def update_ticket
    page.get_by_role('button', name: 'Update', exact: true).click
  end

  context 'when setting a pending reminder' do
    let(:pending_time) { 1.day.from_now.change(hour: 14, min: 37).beginning_of_minute }

    before do
      article

      open_desktop_ticket(ticket)
    end

    def expect_pending_time_saved
      expect(date_input('Pending till')).to have_value(pending_time.strftime('%m/%d/%Y %I:%M %P'))

      update_ticket
      wait_for_mutation('ticketUpdate')

      expect(notification('Ticket updated successfully')).to be_visible
      expect(ticket.reload).to have_attributes(state: have_attributes(name: 'pending reminder'), pending_time: pending_time)
    end

    it 'saves a picked pending time' do
      select_option('State', 'pending reminder')
      pick_date_time('Pending till', pending_time)

      expect_pending_time_saved
    end

    it 'saves a typed pending time' do
      select_option('State', 'pending reminder')
      type_date_time('Pending till', pending_time)

      expect_pending_time_saved
    end
  end

  context 'when editing a ticket', db_strategy: :reset do
    let(:select_field) { create(:object_manager_attribute_select, :shown_screen, name: 'select_field', display: 'Select field', additional_data_options: { options: { '1' => 'Option 1', '2' => 'Option 2', '3' => 'Option 3' } }) }
    let(:text_field)   { create(:object_manager_attribute_text, :shown_screen, name: 'text_field', display: 'Text field') }

    let(:hide_field_in_create) do
      create(:core_workflow,
             :active_and_screen,
             object:  'Ticket',
             screen:  'create_middle',
             perform: {
               'ticket.select_field': {
                 operator: 'hide',
                 hide:     true
               },
             })
    end

    let(:show_field_in_edit) do
      create(:core_workflow,
             :active_and_screen,
             object:  'Ticket',
             screen:  'edit',
             perform: {
               'ticket.select_field': {
                 operator:      'set_mandatory',
                 set_mandatory: true
               },
             })
    end

    before do
      select_field
      text_field
      ObjectManager::Attribute.migration_execute
      hide_field_in_create
      show_field_in_edit
      article

      open_desktop_ticket(ticket)
    end

    it 'works correctly' do

      #
      # Ticket attributes
      #
      fill_field('Text field', 'text content')

      update_ticket

      # Check that select field is mandatory.
      expect(field('Select field')).to contain_text('This field is required.')

      select_option('Select field', 'Option 2')

      update_ticket
      wait_for_mutation('ticketUpdate')

      expect(notification('Ticket updated successfully')).to be_visible
      expect(ticket.reload).to have_attributes(select_field: '2', text_field: 'text content')

      #
      # Tag
      #
      content_sidebar.get_by_role('button', name: 'Add tag', exact: true).click
      search_for_option('Add tag', 'test_tag') { page.keyboard.press('Tab') }
      wait_for_mutation('tagAssignmentAdd')
      expect(notification('Tag added successfully')).to be_visible
      expect(ticket.tag_list).to include('test_tag')

      #
      # Title
      #
      content_header.get_by_role('button', name: 'Edit ticket title').click
      # CommonInlineEdit focuses its field asynchronously (nextTick + queued
      #   task), and page-level keystrokes go to whatever is focused - typing
      #   after the save button renders but before the focus lands loses the
      #   leading keys (produced titles like 'Test initialed' in CI).
      expect(content_header.get_by_role('textbox', name: 'Edit ticket title')).to be_focused
      page.keyboard.type(' changed')
      page.keyboard.press('Enter')
      wait_for_mutation('ticketTitleUpdate')
      expect(notification('Ticket updated successfully')).to be_visible

      expect(content_header.get_by_role('heading', name: 'Test initial changed', exact: true)).to be_visible
      expect(taskbar_tab('Test initial changed')).to be_visible

      #
      # State
      #
      select_option('State', 'closed')

      update_ticket
      wait_for_mutation('ticketUpdate', number: 2)

      expect(notification('Ticket updated successfully')).to be_visible
      expect(ticket.reload.state.name).to eq('closed')

      ticket_tab_link = taskbar_tab('Test initial changed').get_by_role('link')
      expect(ticket_tab_link).to have_attribute('href', "/desktop/tickets/#{ticket.id}")
      expect(ticket_tab_link.get_by_label('closed', exact: true)).to be_visible

      #
      # Reorder taskbar
      #
      main_sidebar.get_by_role('link', name: 'New ticket').click
      expect(field('Text field', within: main_content)).to be_visible
      expect(field('Select field', within: main_content)).to have_count(0)

      expect(taskbar_tabs).to have_text(['Test initial changed', 'Received call'])

      taskbar_tab('Test initial changed').drag_to(taskbar_tab('Received call'))

      wait_for_mutation('userCurrentTaskbarItemListPrio')

      expect(taskbar_tabs).to have_text(['Received call', 'Test initial changed'])

      sign_out(agent)

      sign_in(username: agent.login, password: 'test')

      expect(taskbar_tabs).to have_text(['Received call', 'Test initial changed'])
    end
  end

  context 'when editing a title that wraps' do
    let(:ticket) { create(:ticket, group:, title: Array.new(7, 'A rather long ticket title').join(' ')) }

    before do
      article

      open_desktop_ticket(ticket)
    end

    it 'keeps the title wrapped, with the caret where it was clicked' do
      content_header.get_by_role('heading', name: ticket.title).click(position: { x: 5, y: 5 })

      field = content_header.get_by_role('textbox', name: 'Edit ticket title')
      expect(field).to be_focused

      line_height = field.evaluate('(field) => parseFloat(getComputedStyle(field).lineHeight)')

      expect(field.evaluate('(field) => field.selectionStart')).to be < 'A rather'.length
      expect(field.evaluate('(field) => field.getBoundingClientRect().height')).to be > line_height
    end
  end
end
