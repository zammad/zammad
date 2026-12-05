# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe SsoSettingsTrustedIpsWarning, type: :db_migration do
  before do
    setting = Setting.find_by(name: 'auth_sso')
    setting.preferences[:controller] = 'SettingsAreaSwitch'
    setting.save!
  end

  it 'switches the SSO setting to the controller that shows the trusted IPs warning' do
    migrate

    expect(Setting.find_by(name: 'auth_sso').preferences).to include(controller: 'SettingsAreaSwitchSso')
  end
end
