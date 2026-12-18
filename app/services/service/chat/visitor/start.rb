# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The widget's counterpart of the legacy chat_session_init event. Unlike the event, it asks
#   Service::Chat::VisitorState again whether the topic is offered to the visitor: the answer the
#   widget got on its load may be out of date, and any website can start a chat over the cable.
class Service::Chat::Visitor::Start < Service::Chat::Visitor::Base
  attr_reader :topic_id, :url, :remote_ip, :origin

  def initialize(topic_id:, url: nil, remote_ip: nil, origin: nil)
    @topic_id  = topic_id
    @url       = url
    @remote_ip = remote_ip
    @origin    = origin
  end

  def execute
    ensure_offered!

    # Asked again under the lock: visitors who start at the same moment would each take the last
    #   place of the waiting list. The first answer keeps the country lookup out of the lock.
    session = topic.with_lock do
      ensure_offered!

      ::Chat::Session.create!(chat_id: topic.id, name: '', state: 'waiting', preferences:, visitor_heartbeat_at: Time.current)
    end

    ChatSessionVisitorLookupJob.perform_later(session.id) if remote_ip.present?

    ::Chat.broadcast_agent_state_update([topic.id])

    { session:, position: ::Chat.waiting_chat_count([topic.id]) }
  end

  private

  def topic
    @topic ||= ::Chat.find_by(id: topic_id, active: true) || raise(ActiveRecord::RecordNotFound, 'Could not find the chat topic.') # rubocop:disable Zammad/DetectTranslatableString -- The widget goes by the type of the error and has its own texts.
  end

  # Restricted, offline or with a full waiting list.
  def ensure_offered!
    return if ::Service::Chat::VisitorState.execute(topic_id: topic.id, remote_ip:, origin:)[:state] == 'online'

    raise Exceptions::Forbidden, 'A chat cannot be started in this chat topic.' # rubocop:disable Zammad/DetectTranslatableString -- The widget goes by the type of the error and has its own texts.
  end

  # The participants are the legacy clients. Without the key the session would count as active
  #   forever, see ::Chat::Session#recipients_active?. Location and host name follow from a job:
  #   the widget gives up on an answer that takes longer than a slow lookup can.
  def preferences
    {
      url:          web_address(url),
      participants: [],
      remote_ip:    remote_ip,
      geo_ip:       nil,
      dns_name:     nil,
    }
  end
end
