# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Merge', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent) { create(:agent, groups: [group]) }
  let(:group) { create(:group) }

  let!(:ticket) do
    create(:ticket, group:).tap do |ticket|
      create(:ticket_article, :inbound_email, ticket:, body: 'Hello, I have a question.')
    end
  end

  let!(:duplicate_ticket) do
    create(:ticket, group:).tap do |ticket|
      create(:ticket_article, :inbound_email, ticket:, body: 'Hello, I have the same question again.')
    end
  end

  let(:merge_tickets) { flyout('Merge tickets') }

  context 'when using ticket merge' do

    let!(:macro) do
      create(:macro,
             name:            'Ticket duplicate',
             perform:         {
               'article.note' => {
                 'body' => "This ticket of \#{ticket.customer.fullname} was merged to the original ticket.", 'internal' => 'true',
                 'subject' => 'duplicate ticket'
               },
               'ticket.tags'  => { 'operator' => 'add', 'value' => 'duplicate' }
             },
             ux_flow_next_up: 'none')
    end

    before do
      open_desktop_ticket(duplicate_ticket)
    end

    it 'works correctly', performs_jobs: true do
      content_sidebar.get_by_role('button', name: 'Action menu button').click
      page.get_by_role('menuitem', name: 'Merge', exact: true).click

      # The target ticket field is autofocused, so its dropdown opens by itself.
      expect(field('Target ticket', within: merge_tickets).get_by_role('combobox')).to have_attribute('aria-expanded', 'true')

      search_for_option('Target ticket', ticket.number, within: merge_tickets)
      merge_tickets.get_by_role('button', name: 'Merge', exact: true).click

      expect(notification('Ticket merged successfully')).to be_visible

      expect(related_tickets).to contain_text('Child', useInnerText: true)
      related_tickets.get_by_role('link', name: duplicate_ticket.title, exact: true).click

      expect(ticket_article('merged')).to be_visible
      wait_for_form_to_settle("form-ticket-edit-#{duplicate_ticket.id}")

      page.get_by_role('button', name: 'Drafts & macros').click
      page.get_by_role('menuitem', name: macro.name, exact: true).click

      expect(content_sidebar.get_by_role('group', name: 'Tags')).to contain_text('duplicate', useInnerText: true)
      expect(ticket_article("This ticket of #{duplicate_ticket.customer.fullname} was merged to the original ticket.")).to be_visible
    end
  end
end
