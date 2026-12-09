# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Controllers::ChannelsEmailControllerPolicy < Controllers::ApplicationControllerPolicy
  # The pages of all four email channels show notification delivery, like the notification_sender setting.
  NOTIFICATION_PERMISSIONS = %w[admin.channel_email admin.channel_google admin.channel_microsoft365 admin.channel_microsoft_graph].freeze

  default_permit!('admin.channel_email')
  permit! :notification_overview, to: NOTIFICATION_PERMISSIONS
end
