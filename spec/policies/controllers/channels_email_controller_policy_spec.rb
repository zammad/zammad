# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

describe Controllers::ChannelsEmailControllerPolicy do
  subject { described_class.new(user, record) }

  let(:record_class) { ChannelsEmailController }
  let(:record)       { record_class.new.tap { it.params = {} } }
  let(:user)         { create(:user, roles: [create(:role, permission_names: [permission])]) }

  shared_examples 'showing notification delivery only' do
    it { is_expected.to permit_actions(%i[notification_overview]) }
    it { is_expected.to forbid_actions(%i[index probe outbound inbound verify enable disable destroy group notification]) }
  end

  %w[admin.channel_google admin.channel_microsoft365 admin.channel_microsoft_graph].each do |provider_permission|
    context "with #{provider_permission}" do
      let(:permission) { provider_permission }

      it_behaves_like 'showing notification delivery only'
    end
  end

  context 'with admin.channel_email' do
    let(:permission) { 'admin.channel_email' }

    it { is_expected.to permit_actions(%i[index probe outbound inbound verify enable disable destroy group notification notification_overview]) }
  end

  context 'with the permission of another channel' do
    let(:permission) { 'admin.channel_sms' }

    it { is_expected.to forbid_actions(%i[index notification notification_overview]) }
  end

  context 'with an agent' do
    let(:user) { create(:agent) }

    it { is_expected.to forbid_actions(%i[index notification notification_overview]) }
  end
end
