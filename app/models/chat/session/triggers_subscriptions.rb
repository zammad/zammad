# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Trigger GraphQL subscriptions for the events the legacy delivery sends to the participants.
module Chat::Session::TriggersSubscriptions
  extend ActiveSupport::Concern

  private

  def trigger_subscriptions(message)
    trigger_agent_subscription(message)
    trigger_visitor_subscription(message)
  end

  # To everyone subscribed, the agent who caused the event included: their other windows have no
  #   reply channel, unlike the legacy client the message ignores. A transferred session keeps its agent.
  def trigger_agent_subscription(message)
    return if user_id.blank? || state == 'waiting'

    payload = agent_subscription_payload(message)
    return if payload.blank?

    Gql::Subscriptions::Chat::SessionUpdates.trigger(
      payload,
      arguments: { session_id: Gql::ZammadSchema.id_from_object(self) },
    )
  end

  # In every state, unlike for agents: the position is sent while the session waits. What the visitor
  #   causes comes back to them, a subscription has no sender to leave out.
  def trigger_visitor_subscription(message)
    payload = visitor_subscription_payload(message)&.compact
    return if payload.blank?

    Gql::Subscriptions::Chat::Visitor::SessionUpdates.trigger(
      payload,
      arguments: { session_token: session_id },
    )
  end

  def agent_subscription_payload(message)
    data = message[:data]

    case message[:event]
    when 'chat_session_message'
      { message: data[:message] }
    when 'chat_session_typing'
      # Only the customer's typing is pushed: the agent's own typing goes to the customer, not to their other windows.
      { typing: true } if data[:user_id] != user_id
    when 'chat_session_notice'
      { notice: data[:message] }
    when 'chat_session_left'
      { left_by: data[:realname] }
    when 'chat_session_closed'
      { closed_by: data[:realname] }
    end
  end

  def visitor_subscription_payload(message)
    data = message[:data]

    case message[:event]
    when 'chat_session_queue'
      { position: data[:position] }
    when 'chat_session_start'
      { agent: data[:agent] }
    when 'chat_session_message'
      { message: data[:message] }
    when 'chat_session_typing'
      # Only the agent's typing is pushed: the visitor's own goes to the agent.
      { typing: true } if data[:user_id].present?
    when 'chat_session_notice'
      # A transfer, for example. The pages the visitor moves on to are for the agent.
      { notice: data[:message] } if !data[:from_visitor]
    when 'chat_session_left'
      { left_by: data[:realname] }
    when 'chat_session_closed'
      { closed_by: data[:realname] }
    end
  end
end
