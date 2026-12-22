# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'system/examples/pagination_examples'

RSpec.describe 'Manage > Organizations', type: :system do

  context 'custom attribute' do

    context 'text' do

      context 'linktemplate' do

        it 'creates record', db_strategy: :reset do

          # required to edit attribute in admin interface
          screens = {
            create: { 'admin.organization': { shown: true, required: false } },
            edit:   { 'admin.organization': { shown: true, required: false } },
          }

          attribute = create(:object_manager_attribute_text,
                             object_name:             'Organization',
                             screens:                 screens,
                             additional_data_options: { linktemplate: 'https://example.com' })

          ObjectManager::Attribute.migration_execute

          refresh

          visit 'manage/organizations'

          within(:active_content) do
            click '[data-type="new"]'
          end

          name = "Organization #{SecureRandom.uuid}"

          in_modal do
            fill_in 'name', with: name
            fill_in attribute.name, with: 'value'

            click '.js-submit'
          end

          within(:active_content) do
            expect(page).to have_text name
          end

          organization = Organization.find_by(name: name)
          expect(organization[attribute.name]).to eq('value')

          within(:active_content) do
            click 'td', text: name
          end

          in_modal do
            expect(page).to have_css("[data-attribute-name='#{attribute.name}'] a.controls-button[href='https://example.com']")
          end
        end
      end
    end

    context 'with tree select defaults', db_strategy: :reset do
      let(:screens)               { { create: { '-all-' => { shown: true } } } }
      let!(:tree_attribute)       { create(:object_manager_attribute_tree_select, object_name: 'Organization', screens: screens, default: 'Incident::Hardware::Mouse') }
      let!(:multi_tree_attribute) { create(:object_manager_attribute_multi_tree_select, object_name: 'Organization', screens: screens, default: ['Incident', 'Incident::Hardware::Mouse']) }

      before do
        ObjectManager::Attribute.migration_execute
        refresh

        visit 'manage/organizations'

        within(:active_content) do
          click '[data-type="new"]'
        end
      end

      it 'prefills the default values' do
        in_modal do
          check_tree_select_field_value(tree_attribute.name, 'Incident::Hardware::Mouse')

          expect(page).to have_css("div[data-attribute-name='#{multi_tree_attribute.name}'] span.token-label", exact_text: 'Incident')
          expect(page).to have_css("div[data-attribute-name='#{multi_tree_attribute.name}'] span.token-label", exact_text: 'Incident › Hardware › Mouse')
          expect(find("select[name='#{multi_tree_attribute.name}']", visible: :all).value).to contain_exactly('Incident', 'Incident::Hardware::Mouse')
        end
      end
    end
  end

  context 'with ticket sharing' do
    let(:team_lead)     { create(:role, name: 'Team lead', permission_names: %w[ticket.customer]) }
    let(:customer_role) { Role.find_by(name: 'Customer') }
    let(:organization)  { create(:organization, :sharing_per_role, name: 'Sharing Inc.') }
    let(:nicole)        { create(:customer, firstname: 'Nicole', lastname: 'Sharing', organization:, role_ids: [customer_role.id, team_lead.id]) }

    def pick(picker, value)
      find("[data-attribute-name='#{picker}'] .js-pool .js-option[data-value='#{value}']").click
    end

    before do
      nicole
      organization.update!(sharing_role_ids: [team_lead.id])
      visit 'manage/organizations'
    end

    it 'shows the mode in the list' do
      within(:active_content) do
        expect(page).to have_css('th', text: 'TICKET SHARING')
        expect(find('tr', text: 'Sharing Inc.')).to have_text('Per role')
      end
    end

    it 'creates an organization with roles to share tickets', :aggregate_failures do
      within(:active_content) do
        click '[data-type="new"]'
      end

      in_modal do
        fill_in 'name', with: 'New Sharing Inc.'
        expect(page).to have_no_css("[data-attribute-name='sharing_role_ids']")

        find('select[name=sharing_mode]').select('Per role')
        expect(page).to have_css("[data-attribute-name='sharing_role_ids'] .js-pool .js-option", text: 'Team lead (0)')
        expect(page).to have_no_css("[data-attribute-name='sharing_member_ids']")

        pick('sharing_role_ids', team_lead.id)
        click '.js-submit'
      end

      expect(page).to have_no_css('.modal')
      expect(Organization.find_by(name: 'New Sharing Inc.')).to have_attributes(sharing_mode: 'per_role', sharing_role_ids: [team_lead.id])
    end

    it 'changes the selection to members', :aggregate_failures do
      within(:active_content) do
        click 'td', text: 'Sharing Inc.'
      end

      in_modal do
        expect(page).to have_css("[data-attribute-name='sharing_role_ids'] .js-selected .js-option:not(.is-hidden)", text: 'Team lead (1)')
        expect(page).to have_css("[data-attribute-name='sharing_role_ids'] .js-pool .js-option", text: 'Customer (1)')

        find('select[name=sharing_mode]').select('Per member')
        expect(page).to have_no_css("[data-attribute-name='sharing_role_ids']")

        pick('sharing_member_ids', nicole.id)
        click '.js-submit'
      end

      expect(page).to have_no_css('.modal')
      expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_member_ids: [nicole.id], sharing_role_ids: [])
    end

    it 'clones the mode without the selection', :aggregate_failures do
      within(:active_content) do
        within('tr', text: 'Sharing Inc.') { find('.js-clone').click }
      end

      in_modal do
        expect(page).to have_select('sharing_mode', selected: 'Per role')
        expect(page).to have_css("[data-attribute-name='sharing_role_ids'] .js-pool .js-option", text: 'Team lead (0)')
        expect(page).to have_no_css("[data-attribute-name='sharing_role_ids'] .js-selected .js-option:not(.is-hidden)")

        click '.js-submit'
      end

      expect(page).to have_no_css('.modal')
      expect(Organization.find_by(name: 'Clone: Sharing Inc.')).to have_attributes(sharing_mode: 'per_role', sharing_role_ids: [])
    end
  end

  context 'when ajax pagination' do
    include_examples 'pagination', model: :organization, klass: Organization, path: 'manage/organizations'
  end
end
