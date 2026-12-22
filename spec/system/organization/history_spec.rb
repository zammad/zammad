# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Organization history', type: :system do
  let(:organization) { create(:organization, :sharing_none) }
  let(:member)       { create(:customer, organization:, firstname: 'Sharing', lastname: 'Member') }

  before do
    organization.update!(sharing_mode: 'per_member', sharing_members: [member])
    organization.update!(sharing_mode: 'per_role', sharing_roles: [Role.find_by(name: 'Customer')])

    visit "#organization/profile/#{organization.id}"

    find_by_id('userAction').click
    click('[data-type="history"]')
  end

  it 'names the ticket sharing as the forms do' do
    in_modal do
      expect(page)
        .to have_text("Ticket sharing from 'None' → 'Per member'")
        .and have_text("Shared with members 'Sharing Member'")
        .and have_text("Shared with roles 'Customer'")
        .and have_no_text('sharing_')
    end
  end
end
