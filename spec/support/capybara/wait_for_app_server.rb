# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Capybara waits for the HTTP requests of its server only. The GraphQL operations of the
#   apps and the close of their websocket run in the ActionCable workers, which would otherwise
#   still use the shared database connection while the fixtures roll it back and pin it again.
module ZammadCapybaraWaitForAppServer
  def reset_sessions!
    super
    PlaywrightNative::AppServer.wait_until_idle
  end
end

Capybara.singleton_class.prepend(ZammadCapybaraWaitForAppServer)
