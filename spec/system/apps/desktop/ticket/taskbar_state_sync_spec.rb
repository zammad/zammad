# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Taskbar state sync between browser tabs', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:group)  { create(:group) }
  let(:agent)  { create(:agent, groups: [group]) }
  let(:ticket) { create(:ticket, group:).tap { |ticket| create(:ticket_article, ticket:) } }

  def open_ticket
    open_desktop_ticket(ticket)
    wait_for_subscription_start('userCurrentTaskbarItemStateUpdates')
  end

  def discard_changes_button
    page.get_by_role('button', name: 'Discard your unsaved changes')
  end

  def subscription_update_received?(number)
    test_flag_set?("__gql subscription userCurrentTaskbarItemStateUpdates #{number}")
  end

  def subscription_update_count
    (1..).find { |number| !subscription_update_received?(number) } - 1
  end

  # Waits for a second without a new update. Tabs resetting each other send about 20 a second.
  def wait_for_quiet_subscription_updates
    page.wait_for_function(<<~JS)
      () => {
        let count = 0
        while (window.testFlags.get(`__gql subscription userCurrentTaskbarItemStateUpdates ${count + 1}`, true)) count += 1

        const last = window.lastSubscriptionUpdates
        if (last?.count === count) return Date.now() - last.at > 1000

        window.lastSubscriptionUpdates = { count, at: Date.now() }
        return false
      }
    JS
  rescue Playwright::TimeoutError
    raise 'Subscription userCurrentTaskbarItemStateUpdates did not fall quiet'
  end

  it 'applies the changes of the other tab without echoing the own ones back' do
    open_ticket

    other_tab = open_tab
    on_tab(other_tab) { open_ticket }

    select_option('Priority', '3 high')

    on_tab(other_tab) do
      expect(selected_options('Priority')).to have_text('3 high')

      select_option('State', 'closed')
    end

    expect(selected_options('State')).to have_text('closed')

    # Delivered in order, so an echo of the own change would have been the first update.
    expect(subscription_update_received?(1)).to be(true)
    expect(subscription_update_received?(2)).to be_falsey
  end

  # Both tabs opened the ticket before any form state was stored, so each one works with its own
  #   form ID.
  it 'takes over a ticket update in the other tab without resetting each other' do
    open_ticket

    other_tab = open_tab
    on_tab(other_tab) { open_ticket }

    select_option('Priority', '3 high')

    on_tab(other_tab) do
      expect(selected_options('Priority')).to have_text('3 high')
      expect(discard_changes_button).to be_visible
    end

    page.get_by_role('button', name: 'Update', exact: true).click

    expect(notification('Ticket updated successfully')).to be_visible

    on_tab(other_tab) do
      expect(discard_changes_button).to be_hidden
      wait_for_quiet_subscription_updates
      expect(selected_options('Priority')).to have_text('3 high')

      # The change of the priority and the reset after the update.
      expect(subscription_update_count).to eq(2)
    end

    wait_for_quiet_subscription_updates

    # At most the reset after the other tab took over the update.
    expect(subscription_update_count).to be <= 1
  end
end
