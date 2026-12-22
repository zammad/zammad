# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Revokes what a deactivated or deleted account still holds, and on the user's request everything
#   but the session they are using, which is offered after a password change:
#
# - Its stored sessions, for a deactivated account. They would otherwise outlive the
#   deactivation, so re-activating the account - a compromised one that is disabled and restored
#   afterwards, for instance - would make every session cookie that existed beforehand valid
#   again, an attacker's included. A session the account switched into another user from is
#   dropped even when the account is deleted, since it is served as the switched-to account.
# - Its established real-time connections. A connection keeps the user it was authenticated as
#   for its whole lifetime (see ApplicationCable::Connection), so dropping the session alone
#   would not stop one that is already open from being served.
#
# Drops only the established real-time connections when the organizations or roles of an
#   account change: the account keeps its stored sessions, and the client reconnects with
#   the current memberships.
module User::TerminatesSessions
  extend ActiveSupport::Concern

  included do
    after_update :remember_saved_changes
    after_commit :terminate_sessions, on: :destroy
  end

  class_methods do
    # For a change that affects the memberships of many accounts at once, like the ticket sharing of
    #   an organization: the accounts are not loaded, a connection is addressed by the id alone.
    def note_membership_change_of(user_ids)
      return if user_ids.blank?

      current_transaction.after_commit do
        user_ids.each { |id| ActionCable.server.remote_connections.where(current_user: instantiate('id' => id)).disconnect }
      end
    end
  end

  # For the membership changes that leave no trace in saved_changes, like the ones written through
  #   an association.
  def note_membership_change(_record = nil)
    # A new record cannot hold a connection yet, and the records it is built with would otherwise
    #   count as a change on its first update.
    return if !persisted?

    note_change(:membership_changed)
  end

  # The connections of the session that is kept go as well, since they cannot be told apart from the
  #   others, and simply come back: their session still exists.
  def terminate_other_sessions(current_session_id)
    destroy_stored_sessions(except_session_id: current_session_id)

    terminate_realtime_connections(self)
  end

  # What #terminate_other_sessions destroys, to announce it beforehand.
  def other_sessions(current_session_id)
    owned_stored_sessions(except_session_id: current_session_id)
  end

  private

  # Noted on save: a later touch or nested save in the same transaction replaces saved_changes.
  def remember_saved_changes
    note_change(:access_revoked) if saved_change_to_active?(from: true, to: false)
    note_membership_change if saved_change_to_organization_id?
  end

  # Hooked into the transaction, not the commit callbacks of the record: Rails runs those only on
  #   the last instance of it saved in the transaction, and not at all on an association write.
  def note_change(change)
    transaction = self.class.current_transaction
    hooked      = noted_changes.key?(transaction)

    (noted_changes[transaction] ||= []) << change
    return if hooked

    # A rolled back savepoint discards only what was noted inside it.
    transaction.after_rollback { noted_changes.delete(transaction) }
    transaction.after_commit { act_on_changes }
  end

  # A deactivation terminates the connections along with the sessions.
  def act_on_changes
    changes = noted_changes.values.flatten

    if changes.include?(:access_revoked)
      terminate_sessions
    elsif changes.include?(:membership_changed)
      renew_realtime_connections
    end
  end

  def terminate_sessions
    # Covers a membership change of the same transaction as well, which must not be acted on again.
    forget_changes

    destroy_stored_sessions

    terminate_realtime_connections(self)
  end

  def renew_realtime_connections
    forget_changes

    terminate_realtime_connections(self)
  end

  def forget_changes
    noted_changes.clear
  end

  def noted_changes = @noted_changes ||= {}

  def destroy_stored_sessions(except_session_id: nil)
    destroyed_session_ids = []

    owned_stored_sessions(except_session_id:).each do |session|
      # This account owns the row, so a different user in 'user_id' is the one it switched to.
      switched_to_user_id = session.data['user_id'] if session.data['user_id'] != id

      # A deleted account's own sessions can be left to SessionTimeoutJob, which reaps them
      #   along with everybody else's: they authorize nobody, since every transport looks the
      #   account up and finds it gone. A session it switched into another user from does
      #   authorize somebody, so that one goes here.
      next if destroyed? && switched_to_user_id.blank?

      terminate_switched_realtime_connections(switched_to_user_id)

      session.destroy
      destroyed_session_ids << session.session_id
    end

    log_out_legacy_clients(destroyed_session_ids)
  end

  # A legacy web socket keeps its user in the Sessions store and gets pushes by that user alone
  #   (see Sessions.recipient?), so it is reset to the state of a socket that has not logged in.
  def log_out_legacy_clients(session_ids)
    return if session_ids.empty?

    Sessions.list.each do |client_id, client_session|
      next if session_ids.exclude?(client_session.dig(:user, 'session_id'))

      Sessions.create(client_id, {}, client_session[:meta])
    end
  end

  # The sessions table has no user column, and its data is stored as base64 encoded Marshal, so
  #   there is nothing to filter on in SQL: every row has to be deserialized to find the ones
  #   belonging to this user. Acceptable because revoking an account is rare, as is listing or
  #   ending its sessions after a password change, but it does make bulk revocation - an LDAP sync, a CSV
  #   import, a data privacy task - scale with the number of sessions.
  def owned_stored_sessions(except_session_id: nil)
    Session.find_each.select do |session|
      session_owner_id(session) == id && session.session_id != except_session_id
    end
  end

  # The account a session belongs to, which is not the one it is served as while an admin is
  #   switched into another user: SessionsController#switch_to_user moves the switched-to user
  #   into 'user_id' and remembers the admin in 'switched_from_user_id'. So a session switched
  #   into this account belongs to that admin and is left alone - destroying it would log them
  #   out of their own session, and switching back works from the session alone - while a session
  #   this account switched out of belongs to this account and is dropped.
  def session_owner_id(session)
    # SessionsController#switch_back_to_user sets the key to nil instead of removing it.
    session.data['switched_from_user_id'].presence || session.data['user_id']
  end

  # A session this account switched out of is served as the switched-to user, so its connections
  #   are identified by that user and the disconnect for this account misses them. They have to
  #   go with the session record, or an open one would keep being served - GraphqlChannel runs
  #   whatever it is asked as the user the connection was authenticated as. The switched-to
  #   account's own connections are dropped along with them, since the two cannot be told apart,
  #   and simply come back.
  def terminate_switched_realtime_connections(switched_to_user_id)
    return if switched_to_user_id.blank?

    switched_to_user = User.find_by(id: switched_to_user_id)
    return if !switched_to_user

    terminate_realtime_connections(switched_to_user)
  end

  # Disconnects all connections of the given user, since current_user is the only connection
  #   identifier. The client reconnects, and with the session gone it comes back unauthenticated.
  def terminate_realtime_connections(user)
    ActionCable.server.remote_connections.where(current_user: user).disconnect
  end
end
