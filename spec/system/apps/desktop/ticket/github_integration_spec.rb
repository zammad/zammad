# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > GitHub Integration', app: :desktop_view, authenticated_as: :agent, required_envs: %w[GITHUB_ENDPOINT GITHUB_APITOKEN GITHUB_ISSUE_LINK], type: :playwright do
  let(:agent)         { create(:agent, groups: [group]) }
  let(:group)         { create(:group) }
  let(:customer)      { create(:customer) }

  let(:link_issue) { flyout('GitHub: Link issue') }

  before do
    Setting.set('github_integration', true)
    Setting.set('github_config', {
                  api_token: ENV['GITHUB_APITOKEN'],
                  endpoint:  ENV['GITHUB_ENDPOINT'],
                })
  end

  context 'when creating a ticket' do
    before do
      open_desktop('/ticket/create')
      wait_for_form_to_settle('ticket-create')
    end

    it 'creates a new ticket' do
      fill_field('Title', 'Example Ticket Title')
      search_for_option('Customer', customer.email, option: customer.fullname)
      type_in_editor('Text', 'GitHub Integration Test')

      content_sidebar.get_by_role('button', name: 'GitHub', exact: true).click
      content_sidebar.get_by_role('button', name: 'Link issue', exact: true).click

      fill_field('Issue URL', ENV['GITHUB_ISSUE_LINK'], within: link_issue)
      link_issue.get_by_role('button', name: 'Link issue', exact: true).click

      expect(content_sidebar).to contain_text('#1575 GitHub integration', useInnerText: true)

      page.get_by_role('button', name: 'Create', exact: true).click

      expect(notification('Ticket has been created successfully')).to be_visible

      content_sidebar.get_by_role('button', name: 'GitHub', exact: true).click

      expect(content_sidebar).to contain_text('#1575 GitHub integration', useInnerText: true)
      expect(content_sidebar).to contain_text('4.0', useInnerText: true)
      expect(content_sidebar).to contain_text('Thorsten', useInnerText: true)
      expect(content_sidebar).to contain_text('enhancement', useInnerText: true)
      expect(content_sidebar).to contain_text('integration', useInnerText: true)
    end

  end
end
