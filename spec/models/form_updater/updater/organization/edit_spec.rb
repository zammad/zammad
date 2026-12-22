# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

require 'models/form_updater/concerns/checks_core_workflow_examples'

RSpec.describe(FormUpdater::Updater::Organization::Edit) do
  subject(:resolved_result) do
    described_class.new(
      context:         context,
      relation_fields: relation_fields,
      meta:            meta,
      data:            data,
      id:              nil
    )
  end

  let(:user)    { create(:agent) }
  let(:context) { { current_user: user } }
  let(:meta)    { { initial: true, form_id: SecureRandom.uuid } }
  let(:data)    { {} }
  let(:relation_fields) do
    []
  end

  describe '#authorized?' do
    it 'is authorized for agents' do
      expect(resolved_result.authorized?).to be true
    end

    context 'with a customer opening the form for their own organization' do
      subject(:resolved_result) do
        described_class.new(context:, relation_fields:, meta:, data:, id: Gql::ZammadSchema.id_from_object(organization))
      end

      let(:organization) { create(:organization) }
      let(:user)         { create(:customer, organization:) }

      it 'is not authorized' do
        expect(resolved_result.authorized?).to be false
      end
    end
  end

  describe 'ticket sharing pickers' do
    subject(:resolved_result) do
      described_class.new(context:, relation_fields:, meta:, data:, id: Gql::ZammadSchema.id_from_object(organization))
    end

    let(:organization) { create(:organization, :sharing_per_role, name: 'Sharing Inc.') }
    let(:team_lead)    { create(:role, name: 'Team lead', permission_names: %w[ticket.customer]) }
    let(:former)       { create(:role, name: 'Former lead', permission_names: %w[ticket.customer]) }
    let(:member)       { create(:customer, organization:, role_ids: [Role.find_by(name: 'Customer').id, team_lead.id]) }
    let(:user)         { create(:admin) }
    let(:result)       { resolved_result.tap(&:authorized?).resolve[:fields] }

    before do
      member
      organization.update!(sharing_role_ids: [team_lead.id, former.id])
      former.update!(active: false)
    end

    it 'sends the roles with their member counts and the selection, and shows the role picker', :aggregate_failures do
      expect(result['sharing_role_ids']).to include(
        show:         true,
        initialValue: contain_exactly(team_lead.id, former.id),
        options:      include(
          { value: team_lead.id, label: 'Team lead', memberCount: 1 },
          { value: former.id, label: 'Former lead', memberCount: 0 },
        ).and(not_include(hash_including(value: Role.find_by(name: 'Agent').id))),
      )
      expect(result['sharing_member_ids']).to include(show: false, initialValue: [], options: [])
    end

    context 'with the mode per member' do
      let(:organization) { create(:organization, :sharing_per_member) }
      let(:other)        { create(:customer, organization:) }

      before do
        organization.update!(sharing_mode: 'per_member', sharing_member_ids: [member.id])
        other
      end

      it 'sends the selected members only, and shows the member picker', :aggregate_failures do
        expect(result['sharing_member_ids']).to include(
          show:         true,
          initialValue: [member.id],
          options:      [include(value: member.id, label: member.fullname, user: include('__typename' => 'User', 'id' => Gql::ZammadSchema.id_from_object(member)))],
        )
        expect(result['sharing_role_ids']).to include(show: false)
      end

      context 'with an admin of organizations who may list no users otherwise' do
        let(:user) { create(:user, roles: [create(:role, permission_names: %w[admin.organization])]) }

        it 'sends the selected members all the same' do
          expect(result['sharing_member_ids']).to include(initialValue: [member.id], options: [include(value: member.id, label: member.fullname)])
        end
      end
    end

    context 'without the permission to administrate organizations' do
      let(:user) { create(:agent) }

      it 'sends no picker data and shows no picker', :aggregate_failures do
        expect(result['sharing_role_ids']).to eq(show: false, hidden: false)
        expect(result['sharing_member_ids']).to eq(show: false, hidden: false)
      end
    end

    context 'when the form is not loaded initially' do
      let(:meta) { { initial: false, form_id: SecureRandom.uuid } }

      it 'sends no picker data' do
        expect(result['sharing_role_ids']).not_to have_key(:options)
      end
    end
  end

  include_examples 'FormUpdater::ChecksCoreWorkflow', object_name: 'Organization'
end
