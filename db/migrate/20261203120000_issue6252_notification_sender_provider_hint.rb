# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6252NotificationSenderProviderHint < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    setting = Setting.find_by(name: 'notification_sender')
    return if !setting

    setting.preferences[:controller] = 'SettingsAreaItemNotificationSender'
    setting.save!
  end
end
