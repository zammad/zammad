# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AddVisitorHeartbeatToChatSessions < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')
    return if column_exists?(:chat_sessions, :visitor_heartbeat_at)

    add_column :chat_sessions, :visitor_heartbeat_at, :timestamp, precision: 3, null: true
    Chat::Session.reset_column_information
  end
end
