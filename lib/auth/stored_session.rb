# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# A session of the legacy web socket transport is restored from its stored session record once,
#   at login time, and served from a copy afterwards (see Sessions::Event::Login). Dropping the
#   record does not reach that copy, so whether it still exists is asked here.
module Auth::StoredSession

  # @param session_id [String, nil] the stored id of the record the client session was restored
  #   from. A client session written before the id was carried along has none and keeps being
  #   served, as nothing re-checked it before either.
  #
  # @return [Boolean] whether the session record has been dropped since.
  def self.terminated?(session_id)
    return false if session_id.blank?

    !Session.exists?(session_id: session_id)
  end
end
