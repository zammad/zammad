# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What the legacy event chat_status_customer tells the widget on a page load: whether a chat can be
#   started for the topic, or the visitor's session to go on with. The session is named by its
#   token, the visitor's only credential.
class Service::Chat::VisitorState < Service::Base
  TOPIC_STATES = {
    'chat_disabled'      => 'disabled',
    'offline'            => 'offline',
    'no_seats_available' => 'queue_full',
    'online'             => 'online',
  }.freeze

  # In seconds. The widget waits 15 seconds for its answer, and the cable's workers are shared
  #   with the agents. A country that is not found is not blocked, as in the legacy event.
  COUNTRY_LOOKUP_TIMEOUT = 2

  attr_reader :topic_id, :session_token, :remote_ip, :origin

  def initialize(topic_id:, session_token: nil, remote_ip: nil, origin: nil)
    @topic_id      = topic_id
    @session_token = session_token
    @remote_ip     = remote_ip
    @origin        = origin
  end

  def execute
    return { state: 'disabled' } if !Setting.get('chat')
    return { state: 'unavailable' } if !topic || restricted?

    session_state || topic_state
  end

  private

  def topic
    return @topic if defined?(@topic)

    @topic = ::Chat.find_by(id: topic_id, active: true)
  end

  def restricted?
    topic.blocked_ip?(remote_ip) || topic.blocked_country?(remote_ip, timeout: COUNTRY_LOOKUP_TIMEOUT) || !topic.website_allowed?(origin)
  end

  # By the token alone, as in the legacy event: an agent may have transferred the session to another
  #   topic than the one of the widget.
  def session_state
    session = ::Chat::Session.find_open_by_token(session_token)

    case session&.state
    when 'waiting'
      waiting_state(session)
    when 'running'
      running_state(session)
    end
  end

  # A conversation an agent transferred goes on while it waits, and the accept of the next agent
  #   starts nothing anew: the widget needs it now, with the agent the session keeps until then.
  def waiting_state(session)
    state = { state: 'waiting', position: session.position }

    agent = session.agent_user
    return state if !agent || !session.conversation_underway?

    state.merge(agent:, messages: conversation(session))
  end

  # A session whose agent is gone cannot go on, the visitor gets the state of the topic instead.
  def running_state(session)
    agent = session.agent_user
    return if !agent

    { state: 'running', agent:, messages: conversation(session) }
  end

  def conversation(session)
    session.messages.reorder(:created_at, :id)
  end

  def topic_state
    legacy_state = topic.customer_state

    { state: TOPIC_STATES.fetch(legacy_state[:state]), queue_size: legacy_state[:queue] }
  end
end
