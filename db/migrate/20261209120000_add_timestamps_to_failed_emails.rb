# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AddTimestampsToFailedEmails < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')
    return if column_exists?(:failed_emails, :updated_at)

    add_timestamps :failed_emails, precision: 3, null: true
    FailedEmail.reset_column_information

    now = Time.current
    FailedEmail.update_all(created_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations

    change_column_null :failed_emails, :created_at, false
    change_column_null :failed_emails, :updated_at, false
    FailedEmail.reset_column_information
  end
end
