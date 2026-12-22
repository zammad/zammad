# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Organization Profile', type: :system do
  let(:organization) { create(:organization) }

  describe 'when calling without session' do
    describe 'redirect to' do
      it 'login screen', authenticated_as: false do
        visit "#organization/profile/#{organization.id}"

        expect(page).to have_css('#login')
      end
    end
  end

  it 'does show the edit link' do
    visit "#organization/profile/#{organization.id}"
    click '#userAction label'
    click_on 'Edit'
    modal_ready
  end

  context 'with ticket sharing' do
    let(:organization) { create(:organization, :sharing_per_member) }
    let(:member)       { create(:customer, organization:) }

    before do
      organization.update!(sharing_member_ids: [member.id])

      visit "#organization/profile/#{organization.id}"
      click '#userAction label'
      click_on 'Edit'
    end

    it 'shows the mode and the picker of the mode with the selection', :aggregate_failures do
      in_modal do
        expect(page).to have_select('sharing_mode', selected: 'Per member')
        expect(page).to have_css("[data-attribute-name='sharing_member_ids'] .js-selected .js-option:not(.is-hidden)", text: member.fullname)
        expect(page).to have_no_css("[data-attribute-name='sharing_role_ids']")

        find('select[name=sharing_mode]').select('Per role')
        expect(page).to have_css("[data-attribute-name='sharing_role_ids'] .js-pool .js-option", text: 'Customer (1)')
        expect(page).to have_no_css("[data-attribute-name='sharing_member_ids']")
      end
    end

    context 'without the permission to administrate organizations', authenticated_as: :agent do
      let(:agent) { create(:agent) }

      it 'shows neither the mode nor a picker', :aggregate_failures do
        in_modal do
          expect(page).to have_field('name')
          expect(page).to have_no_select('sharing_mode')
          expect(page).to have_no_css("[data-attribute-name='sharing_member_ids']")
          expect(page).to have_no_css("[data-attribute-name='sharing_role_ids']")

          fill_in 'domain', with: 'agent.example.com'
          click '.js-submit'
        end

        expect(page).to have_no_css('.modal')
        expect(organization.reload).to have_attributes(domain: 'agent.example.com', sharing_mode: 'per_member', sharing_member_ids: [member.id])
      end
    end
  end

  describe 'ticket sharing row' do
    let(:sharing_mode)     { 'per_role' }
    let(:organization)     { create(:organization, sharing_mode:) }
    let(:customer_role)    { Role.find_by(name: 'Customer') }
    let(:team_lead)        { create(:role, name: 'Customer team lead', permission_names: %w[ticket.customer]) }
    let(:members)          { create_list(:customer, 2, organization:) }
    let(:sharing_role_ids) { [customer_role.id] }

    def sharing_row
      find('.profile-detailsEntry', text: %r{Ticket sharing}i)
    end

    before do
      organization.update!(sharing_role_ids:) if sharing_mode == 'per_role'
      organization.update!(sharing_member_ids: members.map(&:id)) if sharing_mode == 'per_member'

      visit "#organization/profile/#{organization.id}"
    end

    it 'shows the mode with the number of selected roles, which follows a saved change' do
      expect(sharing_row).to have_text('Per role (1)')

      organization.update!(sharing_role_ids: [customer_role.id, team_lead.id])

      expect(sharing_row).to have_text('Per role (2)')
    end

    context 'without a selected role' do
      let(:sharing_role_ids) { [] }

      it 'shows the mode with a zero' do
        expect(sharing_row).to have_text('Per role (0)')
      end
    end

    context 'with the mode per member' do
      let(:sharing_mode) { 'per_member' }

      it 'shows the mode with the number of selected members' do
        expect(sharing_row).to have_text('Per member (2)')
      end

      context 'without a selected member' do
        let(:members) { [] }

        it 'shows the mode with a zero' do
          expect(sharing_row).to have_text('Per member (0)')
        end
      end
    end

    {
      'everyone' => 'Everyone',
      'none'     => 'None',
    }.each do |mode, label|
      context "with the mode #{mode}" do
        let(:sharing_mode) { mode }

        it 'shows the mode alone' do
          expect(sharing_row).to have_text(%r{\ATicket sharing\s+#{label}\z}i)
        end
      end
    end

    context 'without the permission to administrate organizations', authenticated_as: :agent do
      let(:agent) { create(:agent) }

      it 'shows no row' do
        expect(page).to have_css('.profile-details')
        expect(page).to have_no_css('.profile-detailsEntry', text: %r{Ticket sharing}i)
      end
    end
  end

  context 'with active attribute' do
    it 'shows regular building icon if organization is active' do
      organization = create(:organization, active: true)

      visit "#organization/profile/#{organization.id}"

      within '.avatar--organization' do
        expect(page).to have_css('.icon-organization')
      end
    end

    it 'shows crossed out building icon if organization is inactive' do
      organization = create(:organization, active: false)

      visit "#organization/profile/#{organization.id}"

      within '.avatar--organization' do
        expect(page).to have_css('.icon-inactive-organization')
      end
    end
  end

  context 'with vip attribute' do
    it 'shows vip crown if organization is vip' do
      organization = create(:organization, vip: true)

      visit "#organization/profile/#{organization.id}"

      within '.avatar--organization' do
        expect(page).to have_css('.icon-crown-silver')
      end
    end

    it 'does not show vip crown if organization is not vip' do
      visit "#organization/profile/#{organization.id}"

      within '.avatar--organization' do
        expect(page).to have_no_css('.icon-crown-silver')
      end
    end
  end

  context 'with members section' do
    let(:members) { organization.members.reorder(id: :asc) }

    before do
      create_list(:customer, 50, organization: organization)
      visit "#organization/profile/#{organization.id}"
    end

    it 'shows first 10 members and loads more on demand' do
      expect(page).to have_text(members[9].fullname)
      expect(page).to have_no_text(members[10].fullname)

      click '.js-showMoreMembers'
      expect(page).to have_text(members[10].fullname)
    end
  end

  context 'when ticket changes in organization profile', authenticated_as: :authenticate do
    let(:ticket) { create(:ticket, title: SecureRandom.uuid, customer: create(:customer, :with_org), group: Group.first) }

    def authenticate
      ticket
      true
    end

    before do
      visit "#organization/profile/#{ticket.customer.organization.id}"
    end

    it 'does update when ticket changes' do
      expect(page).to have_text(ticket.title)
      ticket.update(title: SecureRandom.uuid)
      expect(page).to have_text(ticket.title)
    end
  end
end
