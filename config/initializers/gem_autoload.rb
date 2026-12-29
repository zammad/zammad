# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Only load these gems when they are really used. Threads that use them at the same moment wait until they are loaded.
autoload :Addressable, 'addressable/uri'
autoload :Koala, Rails.root.join('lib/gem_autoload/koala.rb').to_s
