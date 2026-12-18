# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    # The session id is deliberately not a connection identifier: 'where' requires a value for
    #   every identifier, and the public session id of an established connection cannot be
    #   looked up anywhere, since only its hashed private id is stored. Keeping current_user as
    #   the only identifier is what allows all connections of a user to be terminated via
    #   'ActionCable.server.remote_connections.where(current_user: user).disconnect'.
    attr_accessor :sid

    attr_reader :remote_ip, :origin

    # current_user is stored in the context of GraphQL which is persistent
    #   for the scope of a subscription and cannot be changed from within
    #   other subscriptions.
    # Therefore, on login/logout, a new web socket connection must be made to
    #   reflect the changes within GraphQL.
    def connect
      @remote_ip = request.remote_ip
      @origin    = env['HTTP_ORIGIN']

      return log_ignored_session if foreign_origin?
      return if session_id.blank?

      self.current_user = verified_user
      self.sid          = session_id
    end

    # A connection from a website other than Zammad itself, like the one of an embedded chat
    #   widget. It is accepted, but must never act as a user: the browser may send the session
    #   cookie along, and then any website could open a connection as the agent visiting it.
    def foreign_origin?
      return @foreign_origin if defined?(@foreign_origin)

      @foreign_origin = !own_origin?
    end

    # Whether the connection may still be served as the user it was authenticated as. The user
    #   stays attached for the connection's whole lifetime, so while a maintenance mode is on, the
    #   session is verified again for every operation and every subscription update. A session that
    #   meanwhile authorizes somebody else does not count: that takes a new connection, as any login
    #   or logout does.
    def still_authorized?
      return true if !current_user || !Auth::MaintenanceMode.active?

      verified_user == current_user
    end

    private

    # Points at an own origin that is not recognized as such, e.g. behind a proxy rewriting the host.
    def log_ignored_session
      return if session_id.blank?

      logger.info { "Session ignored for a connection from the foreign origin #{origin.inspect}." }
    end

    # Every origin may connect, what a foreign one gets is decided per connection.
    def allow_request_origin?
      true
    end

    # Same rules as ActionCable's own origin check, which would log an error for every foreign connection.
    def own_origin?
      config = ActionCable.server.config
      return true if config.disable_request_forgery_protection

      protocol = Rack::Request.new(env).ssl? ? 'https' : 'http'
      return true if config.allow_same_origin_as_host && env['HTTP_ORIGIN'] == "#{protocol}://#{env['HTTP_HOST']}"

      Array(config.allowed_request_origins).any? { |allowed_origin| allowed_origin === env['HTTP_ORIGIN'] } # rubocop:disable Style/CaseEquality
    end

    # The user the session cookie authorizes right now, with the prerequisites of the HTTP
    #   transport applied (see ApplicationController::Authenticates#authentication_check_prerequesits),
    #   otherwise a session that was retained across a deactivation would stay authorized on this
    #   transport.
    def verified_user
      private_id = Rack::Session::SessionId.new(session_id).private_id

      session = ActiveRecord::SessionStore::Session.find_by(session_id: private_id)
      return if !session

      user = User.find_by(id: session.data['user_id'])

      return if !user&.active?
      return if Auth::SwitchedSession.revoked?(session.data['switched_from_user_id'])
      return if Auth::MaintenanceMode.blocks?(user, switched_from_user_id: session.data['switched_from_user_id'])

      user
    end

    def session_id
      @session_id ||= cookies[Zammad::Application::Initializer::SessionStore::SESSION_KEY]
    end
  end
end
