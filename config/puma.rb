# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Support both ZAMMAD_WEB_CONCURRENCY (as recommended by the Zammad docker stack & documentation)
#   and WEB_CONCURRENCY (Zammad and Rails default).

# Rails might not be available at this point, so we can't use `.presence` here.
def puma_env_presence(key)
  value = ENV[key].to_s.strip
  value.empty? ? nil : value
end

worker_count_key = %w[ZAMMAD_WEB_CONCURRENCY WEB_CONCURRENCY].find { |key| puma_env_presence(key) }

begin
  # Puma takes an integer or 'auto', which it resolves to the number of available processors.
  workers(worker_count_key ? puma_env_presence(worker_count_key) : 0)
rescue ArgumentError
  # Puma's own message names neither the variable nor the value.
  raise ArgumentError, "#{worker_count_key} must be an integer or 'auto' (lowercase), got #{ENV[worker_count_key].inspect}"
end
worker_count = get(:workers)

threads_count_min = Integer(puma_env_presence('MIN_THREADS') || 5)
threads_count_max = Integer(puma_env_presence('MAX_THREADS') || 30)
threads threads_count_min, threads_count_max

environment ENV.fetch('RAILS_ENV', 'development')

preload_app!

# Teach pumactl to use 'SIGWINCH' instead of 'SIGINFO', because the latter is not available on Linux.
if defined?(Puma::ControlCLI) && Zammad::ProcessDebug.enable_thread_status_handler?
  # Suppress const redefinition warning (can't use silence_warnings from Rails here).
  old_verbose = $VERBOSE
  $VERBOSE = nil
  Puma::ControlCLI::CMD_PATH_SIG_MAP = Puma::ControlCLI::CMD_PATH_SIG_MAP.merge({ 'info' => 'SIGWINCH' }).freeze
  $VERBOSE = old_verbose
end

begin
  after_booted do
    AppVersion.start_maintenance_thread(process_name: 'puma')
    Zammad::ProcessDebug.install_thread_status_handler
  end
rescue NoMethodError
  # Workaround for https://github.com/puma/puma/issues/3356, can be removed after this is
  #   solved and a new puma version is released where 'pumactl status' works again.
end

if worker_count.positive?
  before_worker_boot do
    ActiveRecord::Base.establish_connection
    Zammad::ProcessDebug.install_thread_status_handler
  end
end
