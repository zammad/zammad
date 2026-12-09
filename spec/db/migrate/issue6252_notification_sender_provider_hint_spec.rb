# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6252NotificationSenderProviderHint, type: :db_migration do
  let(:setting) { Setting.find_by(name: 'notification_sender') }

  before do
    setting.preferences.delete(:controller)
    setting.save!
  end

  it 'renders the setting with the hint about the provider of the sender', :aggregate_failures do
    expect { migrate }.to change { setting.reload.preferences[:controller] }.to('SettingsAreaItemNotificationSender')
    expect(setting.preferences[:permission]).to include('admin.channel_google')
  end
end
