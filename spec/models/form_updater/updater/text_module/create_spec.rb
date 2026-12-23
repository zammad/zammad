# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe(FormUpdater::Updater::TextModule::Create) do
  subject(:resolved_result) do
    described_class.new(
      context:         { current_user: user },
      relation_fields: [{ name: 'group_ids', relation: 'Group' }],
      meta:            { initial: true, form_id: SecureRandom.uuid },
      data:            {},
      id:              nil
    )
  end

  let(:user)   { create(:admin, groups: []) }
  let!(:group) { create(:group) }

  it 'offers groups the admin has no agent access to' do
    expect(resolved_result.resolve[:fields]['group_ids'][:options]).to include(include(value: group.id))
  end

  context 'with a role allowed only to manage text modules, while customers may create tickets in some groups only' do
    let(:user) { create(:user, roles: [create(:role, permission_names: %w[admin.text_module])]) }

    before { Setting.set('customer_ticket_create_group_ids', [Group.first.id]) }

    it 'offers all groups' do
      expect(resolved_result.resolve[:fields]['group_ids'][:options]).to include(include(value: group.id))
    end
  end

  context 'without the text module permission' do
    let(:user) { create(:agent) }

    it 'is not authorized' do
      expect(resolved_result.authorized?).to be(false)
    end
  end
end
