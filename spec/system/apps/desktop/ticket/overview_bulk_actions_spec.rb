# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Overviews > Bulk Actions', app: :desktop_view, authenticated_as: :authenticate, type: :playwright do
  let(:dispatching_group) { create(:group, name: 'Dispatching') }
  let(:group1)            { create(:group, name: 'First level support') }
  let(:group2)            { create(:group, name: 'Technical assistance') }
  let(:dispatching_role)  { create(:role, name: 'Dispatcher') }
  let(:dispatcher)        { create(:agent, groups: [dispatching_group, group1, group2], roles: [Role.find_by(name: 'Agent'), dispatching_role]) }
  let(:agent1)            { create(:agent, groups: [group1]) }
  let(:agent2)            { create(:agent, groups: [group2]) }
  let(:bulk_edit)         { flyout('Tickets bulk edit') }

  let(:dispatching_overview) do
    create(
      :overview,
      name:      'Tickets for Dispatching',
      prio:      9999,
      roles:     [dispatching_role],
      condition: {
        'ticket.group_id' => {
          operator: 'is',
          value:    dispatching_group.id,
        },
        'ticket.state_id' => {
          operator: 'is',
          value:    Ticket::State.find_by(name: 'new').id,
        },
      },
    )
  end

  let(:similar_tickets) do
    create_list(:ticket, 2, group: dispatching_group, title: 'Similar problem').tap do |tickets|
      tickets.each do |t|
        customer = create(:customer)
        UserInfo.current_user_id = customer.id
        create(:ticket_article, :inbound_email, ticket: t, from: customer.email, body: 'I have the same problem')
        t.update!(customer:)
      end
    end
  end

  let(:exploding_tickets) do
    create_list(:ticket, 3, group: dispatching_group, title: 'Exploding computer').tap do |tickets|
      tickets.each do |t|
        customer = create(:customer)
        UserInfo.current_user_id = customer.id
        create(:ticket_article, :inbound_email, ticket: t, from: customer.email, body: 'My computer just exploded 💥')
        t.update!(customer:)
      end
    end
  end

  let(:spam_tickets) do
    create_list(:ticket, 4, group: dispatching_group, title: '[SPAM] I am a ticket').tap do |tickets|
      tickets.each do |t|
        customer = create(:customer)
        UserInfo.current_user_id = customer.id
        create(:ticket_article, :inbound_email, ticket: t, from: customer.email, body: 'JK, I am spam')
        t.update!(customer:)
      end
    end
  end

  def authenticate
    dispatching_overview && agent1 && agent2 && similar_tickets && exploding_tickets && spam_tickets
    dispatcher
  end

  def select_tickets(*tickets)
    tickets.each do |ticket|
      table_rows('Overview: Tickets for Dispatching')
        .filter(has: visible_text(ticket.number, exact: true))
        .get_by_role('checkbox')
        .click
    end
  end

  def open_bulk_edit
    main_content.get_by_role('button', name: 'Bulk actions', exact: true).click
    wait_for_form_to_settle('form-tickets-bulk-edit')

    # The group field is autofocused, so its dropdown opens by itself.
    expect(field('Group', within: bulk_edit).get_by_role('combobox')).to have_attribute('aria-expanded', 'true')
  end

  def add_note(text)
    field('Note', within: bulk_edit).get_by_role('switch').click
    type_in_editor('Text', text, within: bulk_edit)
  end

  def apply_bulk_edit
    bulk_edit.get_by_role('button', name: 'Apply', exact: true).click
  end

  def expect_tickets_gone(*tickets)
    tickets.each { |ticket| expect(main_content).to not_contain_text(ticket.number) }
  end

  before do
    open_desktop('/tickets/view/')
  end

  it 'can use custom overview and execute bulk actions on tickets' do
    page.get_by_role('navigation', name: 'Overview navigation list').get_by_role('link', name: 'Tickets for Dispatching').click

    main_content.get_by_role('link', name: similar_tickets.first.number, exact: true).click

    expect(main_content).to contain_text('Similar problem')
    expect(main_content).to contain_text('I have the same problem')

    wait_for_form_to_settle("form-ticket-edit-#{similar_tickets.first.id}")

    taskbar_tab('Similar problem').hover
    taskbar_tab('Similar problem').get_by_role('button', name: 'Close this tab').click

    expect(main_content).to contain_text('Tickets for Dispatching')

    select_tickets(*similar_tickets)
    open_bulk_edit

    select_option('Group', 'First level support', within: bulk_edit)
    select_option('Owner', agent1.fullname, within: bulk_edit)
    add_note('Hey, can you please have a look? These tickets are similar to what we had yesterday already. Thanks!')
    apply_bulk_edit

    expect(notification('Bulk action successful for 2 ticket(s).')).to be_visible
    expect_tickets_gone(*similar_tickets)

    select_tickets(*exploding_tickets)
    open_bulk_edit

    select_option('Group', 'Technical assistance', within: bulk_edit)
    select_option('Priority', '3 high', within: bulk_edit)
    add_note("We need your assessment. Is it really possible that the customer's computer exploded?")
    apply_bulk_edit

    expect(notification('Bulk action successful for 3 ticket(s).')).to be_visible
    expect_tickets_gone(*exploding_tickets)

    select_tickets(*spam_tickets)
    open_bulk_edit

    bulk_edit.get_by_role('button', name: 'Macros').click
    page.get_by_role('menuitem', name: 'Close & Tag as Spam').click

    expect(notification('Bulk action successful for 4 ticket(s).')).to be_visible
    expect_tickets_gone(*spam_tickets)
    expect(main_content).to contain_text('Empty overview')
    expect(main_content).to contain_text('No tickets in this state.')
  end
end
