# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

namespace :zammad do
  namespace :website_widgets do
    desc 'Write gzip versions of the checked-in chat and form widgets for websites'
    task :gzip do # rubocop:disable Rails/RakeEnvironment
      # Checked in and loaded by websites, so they are part of no build that could compress them.
      %w[
        public/assets/chat/chat.js
        public/assets/chat/chat.min.js
        public/assets/chat/chat-no-jquery.js
        public/assets/chat/chat-no-jquery.min.js
        public/assets/chat/chat.css
        public/assets/form/form.js
        public/assets/form/form.css
      ].each do |path|
        file = Rails.root.join(path)
        Zlib::GzipWriter.open("#{file}.gz", Zlib::BEST_COMPRESSION) { |gz| gz.write(file.binread) }
      end
    end
  end
end

# These names carry no digest, so in development a leftover .gz would be served instead of an edited widget.
Rake::Task['assets:precompile'].enhance do
  Rake::Task['zammad:website_widgets:gzip'].invoke if Rails.env.production?
end
