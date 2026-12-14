# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Personal Setting > Token Access', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent)     { create(:agent) }
  let(:new_token) { flyout('New personal access token') }

  def open_new_token_flyout
    open_desktop('/personal-setting/token-access')
    main_content.get_by_role('button', name: 'New personal access token').click
  end

  # The badge with the permission key names the row; exact matching is case-sensitive, so the
  #   key `ticket` does not match the label `Ticket`. Collapsed children are hidden.
  def permission(name)
    new_token.get_by_role('treeitem').filter(has: page.get_by_text(name, exact: true).filter(visible: true))
  end

  def create_token
    new_token.get_by_role('button', name: 'Create', exact: true).click
  end

  def expect_token_created(name, permission)
    expect(new_token).to contain_text('For security reasons, the API token is shown only once.', useInnerText: true)

    expect(agent.tokens.find_by(action: 'api'))
      .to have_attributes(name: name, preferences: include('permission' => [permission]))
  end

  context 'when a granted permission has no priority' do
    let(:custom_permission) { create(:permission, name: 'custom_permission', label: 'Custom permission', preferences: {}) }
    let(:custom_role)       { create(:role, permissions: [custom_permission]) }
    let(:agent)             { create(:agent, roles: [Role.find_by(name: 'Agent'), custom_role]) }

    it 'lists the permission and creates a token with it' do
      open_new_token_flyout

      fill_field('Name', 'Custom token', within: new_token)

      permission('custom_permission').get_by_role('switch').click

      create_token

      expect_token_created('Custom token', 'custom_permission')
    end
  end

  context 'when an expiration date is set' do
    let(:tomorrow) { Date.tomorrow }

    def grant_ticket_agent_permission
      permission('ticket').get_by_role('button', name: 'Toggle group').click
      permission('ticket.agent').get_by_role('switch').click
    end

    def expect_token_expiring_tomorrow
      expect_token_created('Expiring token', 'ticket.agent')

      expect(agent.tokens.find_by(action: 'api').expires_at.to_date).to eq(tomorrow)
    end

    it 'creates a token with the picked expiration date' do
      open_new_token_flyout

      fill_field('Name', 'Expiring token', within: new_token)

      pick_date('Expiration date', tomorrow, within: new_token)
      expect(date_input('Expiration date', within: new_token)).to have_value(tomorrow.strftime('%m/%d/%Y'))

      grant_ticket_agent_permission

      create_token

      expect_token_expiring_tomorrow
    end

    it 'creates a token with the typed expiration date' do
      open_new_token_flyout

      fill_field('Name', 'Expiring token', within: new_token)

      type_date('Expiration date', tomorrow, within: new_token)
      expect(date_input('Expiration date', within: new_token)).to have_value(tomorrow.strftime('%m/%d/%Y'))

      grant_ticket_agent_permission

      create_token

      expect_token_expiring_tomorrow
    end
  end

  context 'when the parent of a granted permission is inactive' do
    before { Permission.find_by!(name: 'chat').update!(active: false) }

    it 'lists the permission below a disabled placeholder and creates a token with it' do
      open_new_token_flyout

      fill_field('Name', 'Chat token', within: new_token)

      expect(permission('chat').get_by_role('switch')).to have_attribute('aria-disabled', 'true')

      permission('chat').get_by_role('button', name: 'Toggle group').click
      permission('chat.agent').get_by_role('switch').click

      create_token

      expect_token_created('Chat token', 'chat.agent')
    end
  end
end
