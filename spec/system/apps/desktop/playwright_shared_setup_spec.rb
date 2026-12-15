# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Registered before the group, as in spec/support.
RSpec.configure do |config|
  config.before(:context, configured_context_hooks: true) do
    Tag::Item.create!(name: 'shared-setup-configured-context') if !User.exists?(login: 'admin@example.com')
  end

  config.after(:context, configured_context_hooks: true) do
    Tag::Item.find_by(name: 'shared-setup-configured-context')&.destroy!
  end
end

# The setup shared by native examples (spec/support/playwright/shared_setup.rb). The groups run
#   in this order, each one checks what the ones before it left behind.
RSpec.describe 'Playwright support > Shared setup', app: :desktop_view, authenticated_as: false, order: :defined, type: :playwright do
  def set_up?
    Setting.get('system_init_done') && User.exists?(login: 'admin@example.com')
  end

  def shared?
    PlaywrightNative::SharedSetup.open? && ActiveRecord::Base.lease_connection.open_transactions == 2
  end

  def transaction_id
    ActiveRecord::Base.lease_connection.select_value('SELECT txid_current()')
  end

  context 'with the shared setup' do
    shared_transaction_id = nil # rubocop:disable RSpec/LeakyLocalVariable

    it 'is set up in the shared transaction, and keeps a record of its own' do
      expect([set_up?, shared?]).to eq([true, true])
      expect(transaction_id).to eq(shared_transaction_id ||= transaction_id)

      create(:tag_item, name: 'shared-setup-example')
    end

    it 'is set up in the same shared transaction, without the records of the example before' do
      expect([set_up?, shared?]).to eq([true, true])
      expect(transaction_id).to eq(shared_transaction_id ||= transaction_id)
      expect(Tag::Item.exists?(name: 'shared-setup-example')).to be false
    end
  end

  context 'when performing jobs', performs_jobs: true do
    it 'gets the jobs and job locks of its own setup' do
      expect(set_up?).to be true
      expect(enqueued_jobs.pluck('job_class')).to include('AvatarCreateJob', 'CollectionUpdateJob')
      expect(ActiveJobLock.count).to be_positive
    end
  end

  context 'with a job lock of its context hooks' do
    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      ActiveJobLock.create!(lock_key: 'shared-setup-context-lock', active_job_id: SecureRandom.uuid)
    end

    after(:context) do # rubocop:disable RSpec/BeforeAfterAll
      ActiveJobLock.find_by(lock_key: 'shared-setup-context-lock')&.destroy!
    end

    it 'shares the setup' do
      expect(shared?).to be true
    end

    it 'clears the job locks when performing jobs, those of the context hooks included', performs_jobs: true do
      expect(ActiveJobLock.exists?(lock_key: 'shared-setup-context-lock')).to be false
    end
  end

  context 'with a job lock of its context hooks before a job group' do
    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      ActiveJobLock.create!(lock_key: 'shared-setup-group-lock', active_job_id: SecureRandom.uuid)
    end

    after(:context) do # rubocop:disable RSpec/BeforeAfterAll
      ActiveJobLock.find_by(lock_key: 'shared-setup-group-lock')&.destroy!
    end

    it 'shares the setup before the job group' do
      expect(shared?).to be true
    end

    context 'when performing jobs', performs_jobs: true do
      it 'clears the job locks, those of the context hooks included' do
        expect(ActiveJobLock.exists?(lock_key: 'shared-setup-group-lock')).to be false
      end
    end
  end

  context 'with the shared setup after jobs' do
    it 'is set up again' do
      expect(set_up?).to be true
    end
  end

  context 'without setup', set_up: false do
    set_up_in_context = nil

    # Context hooks run outside of any transaction.
    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      set_up_in_context = set_up?
      Tag::Item.create!(name: 'shared-setup-context')
    end

    after(:context) do # rubocop:disable RSpec/BeforeAfterAll
      Tag::Item.find_by(name: 'shared-setup-context')&.destroy!
    end

    it 'sees no setup, and keeps the records of its context hooks' do
      expect(set_up_in_context).to be false
      expect(set_up?).to be false
      expect(Tag::Item.exists?(name: 'shared-setup-context')).to be true
    end

    context 'with a native group inside', set_up: true do
      it 'is set up, outside of the shared transaction' do
        expect(set_up?).to be true
        expect(PlaywrightNative::SharedSetup.open?).to be false
      end
    end

    context 'with a group after the native one' do
      set_up_in_inner_context = nil

      before(:context) do # rubocop:disable RSpec/BeforeAfterAll
        set_up_in_inner_context = set_up?
        Tag::Item.create!(name: 'shared-setup-inner-context')
      end

      after(:context) do # rubocop:disable RSpec/BeforeAfterAll
        Tag::Item.find_by(name: 'shared-setup-inner-context')&.destroy!
      end

      it 'sees no setup, and keeps the records of its context hooks' do
        expect(set_up_in_inner_context).to be false
        expect(Tag::Item.exists?(name: 'shared-setup-inner-context')).to be true
      end
    end
  end

  context 'with context hooks' do
    set_up_in_context = nil

    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      set_up_in_context = set_up?
      Tag::Item.create!(name: 'shared-setup-native-context')
    end

    after(:context) do # rubocop:disable RSpec/BeforeAfterAll
      Tag::Item.find_by(name: 'shared-setup-native-context')&.destroy!
    end

    it 'shares the setup after its context hooks, and keeps their records' do
      expect(set_up_in_context).to be false
      expect([set_up?, shared?]).to eq([true, true])
      expect(Tag::Item.exists?(name: 'shared-setup-native-context')).to be true
    end
  end

  context 'without setup after a group with context hooks', set_up: false do
    it 'does not get back what the context hooks cleaned up' do
      expect(Tag::Item.exists?(name: 'shared-setup-native-context')).to be false
    end
  end

  context 'with the shared setup before context hooks' do
    it 'is set up' do
      expect(set_up?).to be true
    end
  end

  context 'with context hooks after the shared setup' do
    set_up_in_context = nil

    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      set_up_in_context = set_up?
    end

    it 'sees no setup in its context hooks' do
      expect(set_up_in_context).to be false
      expect(shared?).to be true
    end
  end

  context 'with configured context hooks', configured_context_hooks: true do
    it 'keeps the records of the configured context hooks, which see no setup' do
      expect([set_up?, shared?]).to eq([true, true])
      expect(Tag::Item.exists?(name: 'shared-setup-configured-context')).to be true
    end
  end

  context 'without setup after configured context hooks', set_up: false do
    it 'does not get back what the configured context hooks cleaned up' do
      expect(Tag::Item.exists?(name: 'shared-setup-configured-context')).to be false
    end
  end

  context 'with the shared setup at the end' do
    it 'is set up again, without the records of the context hooks before' do
      expect(set_up?).to be true
      expect(Tag::Item.exists?(name: %w[shared-setup-context shared-setup-inner-context shared-setup-native-context shared-setup-configured-context])).to be false
    end
  end
end
