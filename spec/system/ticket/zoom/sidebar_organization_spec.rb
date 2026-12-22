# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Ticket zoom > Sidebar > Organization', type: :system do
  let(:organization) { create(:organization, :sharing_per_member) }
  let(:members)      { create_list(:customer, 2, organization:) }
  let(:ticket)       { create(:ticket, group: Group.find_by(name: 'Users'), customer: members.first) }

  before do
    organization.update!(sharing_member_ids: members.map(&:id))

    visit "#ticket/zoom/#{ticket.id}"
    click '.tabsSidebar-tab[data-tab=organization]'
  end

  it 'shows the sharing mode with the number of selected members' do
    within '.sidebar[data-tab=organization]' do
      expect(page).to have_css('.sidebar-block', text: %r{Ticket sharing\s+Per member \(2\)}i)
    end
  end
end
