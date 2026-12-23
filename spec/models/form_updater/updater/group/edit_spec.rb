# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe(FormUpdater::Updater::Group::Edit) do
  subject(:resolved_result) do
    described_class.new(
      context:         { current_user: user },
      relation_fields: [{ name: 'email_address_id', relation: 'EmailAddress' }],
      meta:            { initial: true, form_id: SecureRandom.uuid },
      data:            {},
      id:              nil
    )
  end

  let(:user)           { create(:admin) }
  let!(:email_address) { create(:email_address) }

  it 'offers every active email address of the system' do
    expect(resolved_result.resolve[:fields]['email_address_id'][:options]).to include(include(value: email_address.id))
  end
end
