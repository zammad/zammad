# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require_relative '../../../../.dev/rubocop/cop/zammad/migration_up_only'

RSpec.describe RuboCop::Cop::Zammad::MigrationUpOnly, :config do
  let(:new_migration) { "db/migrate/#{described_class::MIGRATION_THRESHOLD}_test.rb" }
  let(:old_migration) { "db/migrate/#{described_class::MIGRATION_THRESHOLD - 1}_test.rb" }

  it 'replaces def change by def up' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def change
            ^^^^^^ Use `def up` instead of `def change`: migrations only run forward.
          add_column :users, :test, :string
        end
      end
    RUBY

    expect_correction(<<~RUBY)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'reports def change without correcting it when def up follows' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def change
            ^^^^^^ Use `def up` instead of `def change`: migrations only run forward.
          add_column :users, :test, :string
        end

        def up
          add_column :users, :other, :string
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports def change without correcting it when def up precedes' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :other, :string
        end

        def change
            ^^^^^^ Use `def up` instead of `def change`: migrations only run forward.
          add_column :users, :test, :string
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports a migration without def up' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
            ^^^^ Add `def up`: without it the migration changes nothing and is still recorded as run.
        def add_test_column
          add_column :users, :test, :string
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports def down' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end

        def down
            ^^^^ Remove `def down`: migrations only run forward.
          remove_column :users, :test
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports def self.down' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end

        def self.down
                 ^^^^ Remove `def self.down`: migrations only run forward.
          remove_column :users, :test
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports def down inside class << self' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        class << self
          def up
            add_column :users, :test, :string
          end

          def down
              ^^^^ Remove `def down`: migrations only run forward.
            remove_column :users, :test
          end
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports public def down' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end

        public def down
                   ^^^^ Remove `def down`: migrations only run forward.
          remove_column :users, :test
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports public def self.down' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end

        public def self.down
                        ^^^^ Remove `def self.down`: migrations only run forward.
          remove_column :users, :test
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'replaces public def change by public def up' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        public def change
                   ^^^^^^ Use `def up` instead of `def change`: migrations only run forward.
          add_column :users, :test, :string
        end
      end
    RUBY

    expect_correction(<<~RUBY)
      class Test < ActiveRecord::Migration[8.1]
        public def up
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'reports a migration with only def change inside class << self' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
            ^^^^ Add `def up`: without it the migration changes nothing and is still recorded as run.
        class << self
          def change
            add_column :users, :test, :string
          end
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports a migration with only def self.up inside class << self' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
            ^^^^ Add `def up`: without it the migration changes nothing and is still recorded as run.
        class << self
          def self.up
            add_column :users, :test, :string
          end
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'reports a migration with only def up and def down on another receiver' do
    expect_offense(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
            ^^^^ Add `def up`: without it the migration changes nothing and is still recorded as run.
        def Helper.up
          add_column :users, :test, :string
        end

        def Helper.down
          remove_column :users, :test
        end
      end
    RUBY

    expect_no_corrections
  end

  it 'accepts def up' do
    expect_no_offenses(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'accepts public def up' do
    expect_no_offenses(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        public def up
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'accepts def self.up' do
    expect_no_offenses(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def self.up
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'accepts def up inside class << self' do
    expect_no_offenses(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        class << self
          def up
            add_column :users, :test, :string
          end
        end
      end
    RUBY
  end

  it 'accepts a migration without def up from before the rule' do
    expect_no_offenses(<<~RUBY, old_migration)
      class Test < ActiveRecord::Migration[8.1]
        def add_test_column
          add_column :users, :test, :string
        end
      end
    RUBY
  end

  it 'accepts def change and def down in migrations from before the rule' do
    expect_no_offenses(<<~RUBY, old_migration)
      class Test < ActiveRecord::Migration[8.1]
        def change
          add_column :users, :test, :string
        end

        def down
          remove_column :users, :test
        end
      end
    RUBY
  end

  it 'accepts def change and def down outside of the migration class' do
    expect_no_offenses(<<~RUBY, new_migration)
      class Test < ActiveRecord::Migration[8.1]
        def up
          Helper.new.change
        end

        class Helper
          def change; end
          def down; end

          class << self
            def down; end
          end
        end

        class OtherHelper
          public def down; end
        end
      end
    RUBY
  end
end
