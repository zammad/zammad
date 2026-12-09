# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require_relative '../../../../.dev/rubocop/cop/zammad/exists_date_time_precision'

RSpec.describe RuboCop::Cop::Zammad::ExistsDateTimePrecision, :config do
  let(:message) { 'Columns of type :datetime, :timestamp and :timestamps need precision: 3 (Rails ignores limit: 3 on :datetime and :timestamps).' }

  it 'accepts precision: 3 in every form' do
    expect_no_offenses(<<~RUBY)
      create_table :users do |t|
        t.timestamps precision: 3, null: false
        t.datetime :seen_at, precision: 3
        t.timestamp :last_login, null: true, precision: 3
        t.column :close_at, :timestamp, precision: 3
      end

      change_table :users do |t|
        t.change :seen_at, :datetime, precision: 3
      end

      add_column :users, :seen_at, :datetime, precision: 3
      change_column :users, :seen_at, :timestamp, limit: 3, precision: 3
      add_timestamps :users, precision: 3
      add_timestamps :users, **options, precision: 3
    RUBY
  end

  it 'ignores columns of other types' do
    expect_no_offenses(<<~RUBY)
      create_table :users do |t|
        t.string :name, limit: 3
        t.column :note, :string, limit: 3
        t.change :note, :text
      end

      add_column :users, :name, :string, limit: 3
    RUBY
  end

  it 'ignores local variables other than the argument of a table block' do
    expect_no_offenses(<<~RUBY)
      rows.each { |row| puts row.timestamp.to_i }

      create_table :users do |t|
        t.string :name
        rows.each { |row| row.datetime }
        rows.each { |t| t.datetime :seen_at }
      end

      table = :users
      table.timestamps
    RUBY
  end

  it 'reports the argument of a table block in a nested block' do
    expect_offense(<<~RUBY)
      create_join_table :users, :groups do |t|
        %w[seen_at read_at].each { |name| t.datetime name }
                                          ^^^^^^^^^^^^^^^ #{message}
      end
    RUBY
  end

  it 'replaces limit: 3 by precision: 3 in a table block' do
    expect_offense(<<~RUBY)
      create_table :users do |t|
        t.timestamps limit: 3, null: false
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.datetime :seen_at, limit: 3
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.timestamp :last_login, limit: 3, null: true
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.column :close_at, :timestamp, limit: 3
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.change :open_at, :datetime, :limit => 3
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      end
    RUBY

    expect_correction(<<~RUBY)
      create_table :users do |t|
        t.timestamps precision: 3, null: false
        t.datetime :seen_at, precision: 3
        t.timestamp :last_login, precision: 3, null: true
        t.column :close_at, :timestamp, precision: 3
        t.change :open_at, :datetime, :precision => 3
      end
    RUBY
  end

  it 'replaces limit: 3 by precision: 3 in schema statements' do
    expect_offense(<<~RUBY)
      add_column :users, :seen_at, :datetime, limit: 3
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      change_column :users, :seen_at, :timestamp, null: true, limit: 3
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      add_timestamps :users, limit: 3
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
    RUBY

    expect_correction(<<~RUBY)
      add_column :users, :seen_at, :datetime, precision: 3
      change_column :users, :seen_at, :timestamp, null: true, precision: 3
      add_timestamps :users, precision: 3
    RUBY
  end

  it 'adds precision: 3 where neither option is given' do
    expect_offense(<<~RUBY)
      create_table :users do |t|
        t.timestamps
        ^^^^^^^^^^^^ #{message}
        t.timestamps null: false
        ^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.datetime :seen_at
        ^^^^^^^^^^^^^^^^^^^ #{message}
      end
    RUBY

    expect_correction(<<~RUBY)
      create_table :users do |t|
        t.timestamps precision: 3
        t.timestamps precision: 3, null: false
        t.datetime :seen_at, precision: 3
      end
    RUBY
  end

  it 'adds precision: 3 inside braces and parentheses' do
    expect_offense(<<~RUBY)
      create_table :users do |t|
        t.timestamps({ null: false })
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.timestamps({})
        ^^^^^^^^^^^^^^^^ #{message}
        t.timestamps()
        ^^^^^^^^^^^^^^ #{message}
      end
    RUBY

    expect_correction(<<~RUBY)
      create_table :users do |t|
        t.timestamps({ precision: 3, null: false })
        t.timestamps({ precision: 3 })
        t.timestamps(precision: 3)
      end
    RUBY
  end

  it 'reports string keys without correcting them' do
    expect_offense(<<~RUBY)
      add_column :users, :seen_at, :datetime, 'precision' => 3
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      add_column :users, :seen_at, :datetime, 'limit' => 3
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
    RUBY

    expect_no_corrections
  end

  it 'reports another limit or precision without correcting it' do
    expect_offense(<<~RUBY)
      add_column :users, :seen_at, :datetime, limit: 4
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      add_column :users, :seen_at, :datetime, precision: 6
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
    RUBY

    expect_no_corrections
  end

  it 'reports an option value that is not a literal without correcting it' do
    expect_offense(<<~RUBY)
      add_column :users, :seen_at, :datetime, precision: nil
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      add_column :users, :seen_at, :datetime, precision: PRECISION
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      add_column :users, :seen_at, :datetime, limit: LIMIT
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
    RUBY

    expect_no_corrections
  end

  it 'reports options with a double splat without correcting them' do
    expect_offense(<<~RUBY)
      create_table :users do |t|
        t.datetime :seen_at, **options
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.datetime :seen_at, precision: 3, **options
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
        t.timestamps limit: 3, **options
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ #{message}
      end
    RUBY

    expect_no_corrections
  end
end
