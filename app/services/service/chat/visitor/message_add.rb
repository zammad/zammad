# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_message event. A waiting session takes
#   messages too: a transferred conversation goes on while it waits for the next agent.
class Service::Chat::Visitor::MessageAdd < Service::Chat::Visitor::Base
  attr_reader :session_token, :content

  def initialize(session_token:, content:)
    @session_token = session_token
    @content       = content
  end

  def execute
    raise Exceptions::UnprocessableContent, __('The message must not be empty.') if content.blank?

    session = open_session(session_token)

    message = with_open_session(session) do
      ::Chat::Message.create!(chat_session_id: session.id, content: content, created_by_id: nil)
    end

    # The subscription of the agent loads the message from the database.
    ApplicationModel.current_transaction.after_commit do
      session.send_to_recipients(
        event: 'chat_session_message',
        data:  {
          session_id: session.session_id,
          message:    message,
        },
      )
    end

    message
  end
end
