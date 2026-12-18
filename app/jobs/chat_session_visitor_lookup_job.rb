# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Looks up the location and the host name of a visitor for the agents. Each lookup can take
#   seconds, which the start of a chat does not wait for.
class ChatSessionVisitorLookupJob < ApplicationJob
  # In seconds, as a plain number: the resolver refuses a duration.
  DNS_TIMEOUT = 3

  # Anyone can start a chat, and a lookup can take its whole timeout.
  low_priority

  def perform(chat_session_id)
    chat_session = Chat::Session.find_by(id: chat_session_id)
    return if !chat_session || chat_session.state == 'closed'

    remote_ip = chat_session.preferences[:remote_ip]
    return if remote_ip.blank?

    found = { geo_ip: Service::GeoIp.location(remote_ip), dns_name: dns_name(remote_ip) }.compact_blank
    return if found.blank?

    # An agent may accept or rename the session meanwhile.
    chat_session.with_lock do
      found.each { |key, value| chat_session.preferences[key] = value }
      chat_session.save!
    end

    Chat.broadcast_agent_state_update([chat_session.chat_id], agent_ids: [chat_session.user_id].compact)
  end

  private

  def dns_name(remote_ip)
    Resolv::DNS.open do |dns|
      dns.timeouts = DNS_TIMEOUT

      dns.getname(remote_ip).to_s
    end
  rescue Resolv::ResolvError
    nil
  end
end
