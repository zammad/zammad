# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_notice event: the visitor went on to another
#   page, or came back to the chat on one. Nothing is stored.
class Service::Chat::Visitor::PageChange < Service::Chat::Visitor::Base
  attr_reader :session_token, :url

  def initialize(session_token:, url:)
    @session_token = session_token
    @url           = url
  end

  def execute
    session = open_session(session_token)
    address = web_address(url)

    return false if !address

    session.send_to_recipients(
      event: 'chat_session_notice',
      data:  {
        session_id:   session.session_id,
        message:      address,
        from_visitor: true,
      },
    )

    true
  end
end
