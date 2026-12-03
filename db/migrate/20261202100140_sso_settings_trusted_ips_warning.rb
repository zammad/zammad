# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class SsoSettingsTrustedIpsWarning < ActiveRecord::Migration[8.1]
  def change
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    setting = Setting.find_by(name: 'auth_sso')
    return if !setting

    setting.preferences[:controller] = 'SettingsAreaSwitchSso'
    setting.save!
  end
end
