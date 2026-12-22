# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CoreWorkflow::Custom::AdminOrganizationSharing, type: :model do
  let(:organization)    { create(:organization, :sharing_per_role) }
  let(:customer_role)   { Role.find_by(name: 'Customer') }
  let(:team_lead)       { create(:role, name: 'Team lead', permission_names: %w[ticket.customer]) }
  let(:zoe)             { create(:customer, firstname: 'Zoe', lastname: 'Adams', organization:) }
  let(:anna)            { create(:customer, firstname: 'Anna', lastname: 'Brown', organization:, role_ids: [customer_role.id, team_lead.id]) }
  let(:action_user)     { create(:admin) }
  let(:screen)          { 'edit' }
  let(:params)          { { 'id' => organization.id } }
  let(:payload)         { { 'event' => 'core_workflow', 'request_id' => 'default', 'class_name' => 'Organization', 'screen' => screen, 'params' => params } }
  let(:perform_options) { {} }
  let(:result)          { CoreWorkflow.perform(payload:, user: action_user, **perform_options) }

  before { zoe && anna }

  context 'with the saved mode per role' do
    it 'shows the role picker with the eligible roles and their member counts', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'show', 'sharing_member_ids' => 'remove')
      expect(result[:fill_in]).not_to have_key('sharing_member_options')
      expect(result[:fill_in]['sharing_role_options']).to include(
        { 'value' => customer_role.id, 'name' => 'Customer', 'count' => 2 },
        { 'value' => team_lead.id, 'name' => 'Team lead', 'count' => 1 },
      ).and(not_include(hash_including('value' => Role.find_by(name: 'Agent').id)))
    end

    context 'when a selected role was deactivated since' do
      before do
        organization.update!(sharing_role_ids: [team_lead.id])
        team_lead.update!(active: false)
      end

      it 'still offers it, so that the form keeps it' do
        expect(result[:fill_in]['sharing_role_options']).to include(hash_including('value' => team_lead.id))
      end
    end
  end

  context 'with the submitted mode per member' do
    let(:params) { { 'id' => organization.id, 'sharing_mode' => 'per_member' } }

    it 'shows the member picker with the members by name', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'remove', 'sharing_member_ids' => 'show')
      expect(result[:fill_in]).not_to have_key('sharing_role_options')
      expect(result[:fill_in]['sharing_member_options']).to eq(
        [
          { 'value' => anna.id, 'name' => 'Anna Brown', 'title' => anna.email },
          { 'value' => zoe.id, 'name' => 'Zoe Adams', 'title' => zoe.email },
        ]
      )
    end

    context 'when a selected member left the organization since' do
      before do
        organization.update!(sharing_mode: 'per_member', sharing_member_ids: [zoe.id])
        zoe.update!(organization: nil)
      end

      it 'still offers them, so that the form keeps them' do
        expect(result[:fill_in]['sharing_member_options']).to include(hash_including('value' => zoe.id))
      end
    end
  end

  context 'when a pick in a picker runs the workflows' do
    let(:payload) { super().merge('last_changed_attribute' => 'sharing_role_ids') }

    it 'shows the picker without sending its options again', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'show')
      expect(result[:fill_in]).not_to have_key('sharing_role_options')
    end
  end

  context 'when the mode changes' do
    let(:params)  { { 'id' => organization.id, 'sharing_mode' => 'per_member' } }
    let(:payload) { super().merge('last_changed_attribute' => 'sharing_mode') }

    it 'sends the options of the new picker' do
      expect(result[:fill_in]).to have_key('sharing_member_options')
    end
  end

  %w[none everyone].each do |mode|
    context "with the submitted mode #{mode}" do
      let(:params) { { 'id' => organization.id, 'sharing_mode' => mode } }

      it 'removes both pickers', :aggregate_failures do
        expect(result[:visibility]).to include('sharing_role_ids' => 'remove', 'sharing_member_ids' => 'remove')
        expect(result[:fill_in].keys).to not_include('sharing_role_options', 'sharing_member_options')
      end
    end
  end

  context 'when creating an organization' do
    let(:screen) { 'create' }
    let(:params) { { 'sharing_mode' => 'per_role' } }

    it 'offers the eligible roles without members', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'show')
      expect(result[:fill_in]['sharing_role_options']).to include({ 'value' => team_lead.id, 'name' => 'Team lead', 'count' => 0 })
    end
  end

  context 'without the permission to administrate organizations' do
    let(:action_user) { create(:agent) }

    it 'removes both pickers', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'remove', 'sharing_member_ids' => 'remove')
      expect(result[:fill_in].keys).to not_include('sharing_role_options', 'sharing_member_options')
    end
  end

  context 'when the apps run Core Workflow through the form updater' do
    let(:perform_options) { { assets: false, form_updater: true } }

    it 'shows the picker without its options', :aggregate_failures do
      expect(result[:visibility]).to include('sharing_role_ids' => 'show')
      expect(result[:fill_in]).not_to have_key('sharing_role_options')
    end
  end

  context 'when a save validates the workflows' do
    let(:perform_options) { { assets: false } }

    it 'skips the options' do
      expect(result[:fill_in]).not_to have_key('sharing_role_options')
    end
  end
end
