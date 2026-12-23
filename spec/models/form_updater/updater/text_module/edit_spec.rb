# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe(FormUpdater::Updater::TextModule::Edit) do
  subject(:resolved_result) do
    described_class.new(
      context:         { current_user: user },
      relation_fields: [{ name: 'group_ids', relation: 'Group' }],
      meta:            { initial: true, form_id: SecureRandom.uuid },
      data:            {},
      id:              Gql::ZammadSchema.id_from_object(text_module)
    )
  end

  let(:user)        { create(:admin, groups: []) }
  let(:group)       { create(:group) }
  let(:text_module) { create(:text_module, groups: [group]) }

  it 'offers groups the admin has no agent access to' do
    resolved_result.authorized?

    expect(resolved_result.resolve[:fields]['group_ids'][:options]).to include(include(value: group.id))
  end

  context 'without the text module permission' do
    let(:user) { create(:agent) }

    it 'is not authorized' do
      expect(resolved_result.authorized?).to be(false)
    end
  end
end
