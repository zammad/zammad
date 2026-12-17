# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Online Notifications', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:group)    { create(:group) }
  let(:agent)    { create(:agent, groups: [group]) }
  let(:agent_b)  { create(:agent, groups: [group]) }
  let(:ticket)   { create(:ticket, group:) }
  let(:ticket_b) { create(:ticket, group:) }

  let(:online_notification)            { create(:online_notification, user: agent, created_by: agent_b, updated_by: agent_b, o: ticket, type_name: 'update') }
  let(:online_notification_new_ticket) { create(:online_notification, user: agent, created_by: agent_b, updated_by: agent_b, o: ticket_b, type_name: 'create') }

  let(:unseen_count)  { page.get_by_role('status', name: 'Unseen notifications count') }
  let(:notifications) { page.get_by_role('region', name: 'Notifications') }

  context 'when receiving a new ticket notification' do
    before do
      online_notification

      open_desktop('/')
    end

    it 'receives an online notification' do
      expect(unseen_count).to have_text('1')
      # The badge only clears on the count update that marking all as read pushes.
      wait_for_subscription_listener('onlineNotificationsCount', scope: agent)

      notifications_button.click

      updated_message = "#{agent_b.fullname} updated ticket"
      updated_ticket  = notifications.get_by_role('link', name: updated_message)
      expect(updated_ticket).to be_visible
      expect(updated_ticket).to contain_text(updated_message)

      notifications.get_by_role('button', name: 'mark all as read').click
      wait_for_mutation('onlineNotificationMarkAllAsSeen')

      expect(updated_ticket).to contain_text(updated_message)
      expect(updated_ticket).to have_css('opacity', '0.3')
      # Without the badge gone, the check for the next notification would pass on this one.
      expect(unseen_count).to have_count(0)

      open_personal_settings(agent, 'Notifications')

      main_content.get_by_role('checkbox', name: 'New ticket - All tickets', exact: true).check
      main_content.get_by_role('checkbox', name: 'Ticket update - All tickets', exact: true).check

      main_content.get_by_role('button', name: 'Save changes', exact: true).click

      wait_for_mutation('userCurrentNotificationPreferencesUpdate')

      expect(agent.reload.preferences['notification_config']['matrix']).to include(
        'create'           => include(
          'criteria' => include('owned_by_me' => true, 'owned_by_nobody' => true, 'subscribed' => true, 'no' => true),
          'channel'  => include('email' => true, 'online' => true)
        ),
        'update'           => include(
          'criteria' => include('owned_by_me' => true, 'owned_by_nobody' => true, 'subscribed' => true, 'no' => true),
          'channel'  => include('email' => true, 'online' => true)
        ),
        'reminder_reached' => include(
          'criteria' => include('owned_by_me' => true, 'owned_by_nobody' => false, 'subscribed' => false, 'no' => false),
          'channel'  => include('email' => true, 'online' => true)
        ),
        'escalation'       => include(
          'criteria' => include('owned_by_me' => true, 'owned_by_nobody' => false, 'subscribed' => false, 'no' => false),
          'channel'  => include('email' => true, 'online' => true)
        )
      )

      online_notification_new_ticket

      expect(unseen_count).to have_text('1')

      notifications_button.click

      created_message = "#{agent_b.fullname} created ticket"
      created_ticket  = notifications.get_by_role('link', name: created_message)
      created_ticket.click

      expect(page).to have_url(%r{/desktop/tickets/#{ticket_b.id}$})

      notifications_button.click

      expect(created_ticket).to contain_text(created_message)
      expect(created_ticket).to have_css('opacity', '0.3')
    end
  end
end
