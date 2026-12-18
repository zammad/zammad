# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

namespace :zammad do
  namespace :chat_widget do
    desc 'Build the script of the chat widget for websites'
    task :build do # rubocop:disable Rails/RakeEnvironment
      sh 'pnpm', 'run', 'build:chat-widget'
    end
  end
end

# The script is not part of the main Vite build: a website needs one classic script, not modules.
Rake::Task['assets:precompile'].enhance do
  Rake::Task['zammad:chat_widget:build'].invoke
end
