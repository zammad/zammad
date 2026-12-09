# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe RestoreDatetimePrecision, db_strategy: :reset, type: :db_migration do
  def column(table, name)
    ActiveRecord::Base.connection.columns(table).find { |column| column.name == name }
  end

  context 'when columns have a precision of 6' do
    before do
      change_table :push_subscriptions, bulk: true do |t|
        t.change :created_at, :datetime, precision: 6
        t.change :updated_at, :datetime, precision: 6
      end
      change_column :tokens, :expires_at, :datetime, precision: 6
      [PushSubscription, Token].each(&:reset_column_information)
    end

    it 'sets them to a precision of 3', :aggregate_failures do
      migrate

      expect(column(:push_subscriptions, 'created_at').precision).to eq(3)
      expect(column(:push_subscriptions, 'updated_at').precision).to eq(3)
      expect(column(:tokens, 'expires_at').precision).to eq(3)
    end

    it 'keeps the null constraints', :aggregate_failures do
      migrate

      expect(column(:push_subscriptions, 'created_at').null).to be(false)
      expect(column(:tokens, 'expires_at').null).to be(true)
    end

    it 'keeps other columns of the table untouched' do
      expect { migrate }.not_to change { column(:tokens, 'created_at').sql_type }
    end

    it 'lets statements prepared before it read the tables afterwards' do
      Token.find_by(name: 'none')

      migrate

      expect { Token.find_by(name: 'none') }.not_to raise_error
    end

    it 'resets the column information of the models' do
      expect { migrate }.to change { Token.columns_hash['expires_at'].precision }.from(6).to(3)
    end

    it 'rounds stored values to milliseconds' do
      token = create(:token, expires_at: Time.utc(2030, 1, 1, 12, 0, 0, 123_567))

      migrate

      expect(token.reload.expires_at).to eq(Time.utc(2030, 1, 1, 12, 0, 0, 124_000))
    end
  end

  context 'when columns have no precision' do
    before do
      change_column :import_jobs, :created_at, :datetime, precision: nil
      change_column :oauth_access_tokens, :revoked_at, :datetime, precision: nil
      [ImportJob, Doorkeeper::AccessToken].each(&:reset_column_information)
    end

    it 'sets them to a precision of 3', :aggregate_failures do
      migrate

      expect(column(:import_jobs, 'created_at').sql_type).to eq('timestamp(3) without time zone')
      expect(column(:oauth_access_tokens, 'revoked_at').sql_type).to eq('timestamp(3) without time zone')
    end

    it 'resets the column information of the Doorkeeper models' do
      expect { migrate }.to change { Doorkeeper::AccessToken.columns_hash['revoked_at'].precision }.from(nil).to(3)
    end
  end

  context 'when all columns have a precision of 3' do
    it 'changes no table' do
      migration = nil

      migrate do |instance|
        migration = instance
        allow(instance).to receive(:change_table).and_call_original
      end

      expect(migration).not_to have_received(:change_table)
    end
  end
end
