# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# A hung example, e.g. two threads waiting on the shared database connection, would otherwise
#   keep the CI job busy until its timeout, without telling where it hangs.
BROWSER_APP_EXAMPLE_TIMEOUT = 10.minutes

RSpec.configure do |config|
  config.around(:each, browser_app: true) do |example|
    finished = false
    lock     = Mutex.new

    watchdog = Thread.new do
      sleep BROWSER_APP_EXAMPLE_TIMEOUT

      lock.synchronize do
        next if finished

        warn "#{example.location} did not finish within #{BROWSER_APP_EXAMPLE_TIMEOUT.inspect}, its threads:"
        Zammad::ProcessDebug.dump_thread_status

        Thread.main.raise "Example did not finish within #{BROWSER_APP_EXAMPLE_TIMEOUT.inspect}"
      end

      next if finished

      # A thread waiting for the connection lock ignores the error, so the process has to end.
      sleep 1.minute
      exit!(1)
    end

    # The error of the watchdog may only interrupt the example, never the clean-up below: a
    #   surviving watchdog would end the process during a later example.
    Thread.handle_interrupt(Object => :never) do
      Thread.handle_interrupt(Object => :immediate) { example.run }
    ensure
      lock.synchronize { finished = true }
      watchdog.kill
      watchdog.join
    end
  end
end
