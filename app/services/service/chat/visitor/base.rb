# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What the visitor of a website does in a chat, through the widget and without a user. The session
#   is named by its token, the visitor's only credential.
class Service::Chat::Visitor::Base < Service::Base
  # Addresses come from the public and are shown to agents as links.
  WEB_ADDRESS            = %r{\Ahttps?://\S+\z}i
  WEB_ADDRESS_MAX_LENGTH = 2048

  # A visitor acts without a user, also in a browser that is logged in to Zammad: otherwise their
  #   messages would be stored as written by that user, and shown as the agent's.
  def self.execute(...)
    UserInfo.with_user_id(nil) { super }
  end

  private

  def open_session(session_token)
    ::Chat::Session.find_open_by_token!(session_token)
  end

  # The session can be closed between its load and the write, by the agent or by the clean-up.
  def with_open_session(session)
    session.with_lock do
      raise ::Chat::Session.not_open_error if session.state == 'closed'

      yield
    end
  end

  def web_address(value)
    address = value.to_s.strip

    address if address.length <= WEB_ADDRESS_MAX_LENGTH && address.match?(WEB_ADDRESS)
  end
end
