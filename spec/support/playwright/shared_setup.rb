# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module PlaywrightNative
  # The auto wizard sets the system up once for the browser examples that follow, not in every
  #   one. It runs inside a transaction that stays open on the pinned connection; the transaction
  #   of each example nests in it as a savepoint (the pool counts its pins), so an example's
  #   rollback keeps the setup, and nothing is ever committed. Another savepoint in between
  #   catches what the app writes after that rollback.
  module SharedSetup
    TYPES = %i[playwright system].freeze

    class << self
      def open
        close if open? && !intact?
        return discard_late_work if open?

        pool.pin_connection!(true)
        @open = true

        set_up
        begin_savepoint(pool.lease_connection)
      rescue
        close(check: false)
        raise
      end

      def close(check: true)
        return if !open?

        begin
          transaction_status if check
        ensure
          @open = false
          unpin
        end
      end

      def open?
        @open.present?
      end

      # Examples performing jobs get the wizard's jobs and job locks of their own, from the
      #   wizard in every example (capybara/set_up.rb) after the job helpers reset them. Schema
      #   changes (db_strategy: :reset) share as well: they roll back with the savepoint.
      def for?(metadata)
        TYPES.include?(metadata[:type]) && metadata.fetch(:set_up, true) && !metadata[:performs_jobs]
      end

      def shares?(example)
        for?(example.metadata) && example.example_group.parent_groups.all? { |group| for?(group.metadata) }
      end

      private

      def set_up
        Rails.cache.clear
        Setting.reload

        Rake::Task['zammad:setup:auto_wizard'].execute if !Setting.get('system_init_done')
      ensure
        # The wizard leaves its user and model events on the thread, else only the first
        #   example after a setup would see them.
        UserInfo.current_user_id = nil
        TransactionDispatcher.reset
      end

      # A request of the page that Rails gets to only after the rollback of its example would
      #   otherwise change the setup of all examples that follow.
      def discard_late_work
        connection = pool.lease_connection

        connection.lock.synchronize do
          roll_back_to_set_up(connection)
          begin_savepoint(connection)
        end
      end

      def begin_savepoint(connection)
        connection.begin_transaction(joinable: false, _lazy: false)
      end

      def roll_back_to_set_up(connection)
        connection.rollback_transaction while connection.open_transactions > 1
      end

      def unpin
        connection = pool.lease_connection

        # Without a transaction in the database there is no savepoint to roll back to.
        connection.reset! if database_transaction_status(connection) == PG::PQTRANS_IDLE
        roll_back_to_set_up(connection)
      ensure
        pool.unpin_connection!
      end

      # A reconnect ends the transaction and the setup with it, a failed statement after the
      #   rollback of an example leaves it aborted.
      def intact?
        transaction_status == PG::PQTRANS_INTRANS
      end

      # A COMMIT that Rails did not issue would have kept the setup in the database, nothing can
      #   roll that back.
      def transaction_status
        connection = pool.lease_connection
        status     = database_transaction_status(connection)

        if connection.transaction_open? == (status == PG::PQTRANS_IDLE)
          raise 'The transaction of the shared setup ended outside of Rails, the database may keep the setup.'
        end

        status
      end

      # The public raw_connection would switch lazy transactions off for the rest of the run.
      def database_transaction_status(connection)
        connection.send(:any_raw_connection).transaction_status
      end

      def pool
        ActiveRecord::Base.connection_pool
      end
    end

    # Context hooks run outside of the examples' transactions, else their records would vanish with
    #   the shared one. RSpec runs all of them through this internal method, also those of gems.
    module ContextHooks
      def run_owned_hooks_for(position, scope, example_or_group)
        close_shared_setup(position) if scope == :context && matching_hooks_for(position, scope, example_or_group).any?
        super
      end

      private

      # RSpec runs after(:context) hooks in an ensure, an error there would abort the whole run.
      def close_shared_setup(position)
        SharedSetup.close
      rescue => e
        raise if position == :before

        RSpec.configuration.reporter.notify_non_example_exception(e, 'An error occurred before an `after(:context)` hook.')
      end
    end
  end
end

if !RSpec::Core::Hooks::HookCollections.method_defined?(:run_owned_hooks_for) || !RSpec::Core::Hooks::HookCollections.method_defined?(:matching_hooks_for)
  raise 'RSpec runs its context hooks in another way, adapt the shared setup of the Playwright specs.'
end

RSpec::Core::Hooks::HookCollections.prepend(PlaywrightNative::SharedSetup::ContextHooks)

RSpec.configure do |config|
  # It wraps the transaction of rspec-rails, which begins in an around hook of the example group.
  config.around do |example|
    if PlaywrightNative::SharedSetup.shares?(example)
      PlaywrightNative::SharedSetup.open
    else
      PlaywrightNative::SharedSetup.close
    end

    example.run

    # As a precaution, the example after a failed one gets a new setup. A pending example keeps
    #   its failure apart from the exception.
    PlaywrightNative::SharedSetup.close if example.exception || example.execution_result.pending_exception
  end

  # The job helpers clear the jobs and their locks in an around hook outside of this one
  #   (active_job.rb). Context hooks run before it, those of a single example included.
  [{ performs_jobs: true }, { type: :job }].each do |metadata|
    config.before(:context, metadata) do
      PlaywrightNative::SharedSetup.close
    end
  end

  config.after(:suite) do
    PlaywrightNative::SharedSetup.close
  end
end
