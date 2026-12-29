# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# koala requires addressable itself. Load it through its autoload first, otherwise other threads could see a half-loaded
#   Addressable module without Addressable::URI.
Object.const_get(:Addressable)

require 'koala'
