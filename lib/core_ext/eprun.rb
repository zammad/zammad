# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'eprun'

# https://github.com/zammad/zammad/issues/6623
#
# The gem keeps its Unicode version per thread and sets it only in the thread
# that loads the gem. TwitterCldr loads it on first use, so normalization, which
# collation relies on, failed in every other thread.
#
# Remove this file and its spec once the gem provides the version in every thread.
module Eprun
  module DefaultVersionInEveryThread
    def current_version
      super || Eprun::UcdVersion.latest
    end
  end

  singleton_class.prepend(DefaultVersionInEveryThread)
end
