# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Concerns::UpdatesRecord do
  subject(:service) { service_class.new(record: text_module, data: { name: 'Renamed' }) }

  let(:service_class) do
    Class.new(Service::Base) do
      include Service::Concerns::UpdatesRecord
    end
  end
  let(:text_module) { create(:text_module) }
  let(:user)        { create(:admin) }

  before { UserInfo.current_user_id = user.id }

  it 'updates the record and returns it' do
    expect(service.execute).to eq(text_module).and have_attributes(name: 'Renamed')
  end

  it 'saves under a lock' do
    allow(text_module).to receive(:with_lock).and_call_original
    service.execute
    expect(text_module).to have_received(:with_lock)
  end

  context 'when the policy does not allow the user to update it' do
    let(:user) { create(:agent) }

    it 'keeps it' do
      expect { service.execute }.to raise_error(Pundit::NotAuthorizedError).and not_change { text_module.reload.name }
    end
  end
end
