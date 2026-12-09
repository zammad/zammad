# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AddTimestampsToFailedEmails, db_strategy: :reset, type: :db_migration do
  def schema
    ActiveRecord::Base.connection.columns(:failed_emails).map { |column| [column.name, column.sql_type, column.null, column.default] }
  end

  def remove_failed_email_timestamps
    remove_timestamps :failed_emails
    FailedEmail.reset_column_information
  end

  context 'without the timestamps' do
    it 'adds them as on a fresh system' do
      fresh = schema
      remove_failed_email_timestamps

      migrate

      expect(schema).to eq(fresh)
    end

    it 'sets them on existing rows' do
      failed_email = create(:failed_email)
      remove_failed_email_timestamps
      freeze_time

      migrate

      expect(failed_email.reload).to have_attributes(created_at: Time.current, updated_at: Time.current)
    end
  end

  context 'with the timestamps' do
    it 'keeps the table as it is' do
      expect { migrate }.not_to change { schema }
    end
  end
end
