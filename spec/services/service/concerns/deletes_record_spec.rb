# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Concerns::DeletesRecord do
  subject(:service) { service_class.new(record:) }

  let(:service_class) do
    Class.new(Service::Base) do
      include Service::Concerns::DeletesRecord
    end
  end

  let(:user) { create(:admin) }

  before { UserInfo.current_user_id = user.id }

  context 'with a record nothing refers to' do
    let(:record) { create(:text_module) }

    it 'deletes it' do
      expect { service.execute }.to change { TextModule.exists?(record.id) }.to(false)
    end

    context 'when the policy does not allow the user to delete it' do
      let(:user) { create(:agent) }

      it 'keeps it' do
        expect { service.execute }.to raise_error(Pundit::NotAuthorizedError).and not_change { TextModule.exists?(record.id) }
      end
    end
  end

  context 'with a record another object refers to' do
    let(:record) { create(:webhook) }

    before do
      # Webhooks have no policy yet, only the refusal of the model is of interest here.
      allow(Pundit).to receive(:authorize)

      create(:trigger, perform: { 'notification.webhook' => { 'webhook_id' => record.id.to_s } })
    end

    it 'keeps it and names the referencing object' do
      expect { service.execute }.to raise_error(Exceptions::UnprocessableContent, %r{referenced by other object})
    end
  end
end
