# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Sessions::Event::Base

  # Abstract event classes only provide shared behaviour for their subclasses
  # and cannot be dispatched by their event name.
  def self.abstract_event
    @abstract_event = true
  end

  def self.abstract_event?
    @abstract_event == true
  end

  abstract_event

  # Only websocket connections provide a client entry, AJAX long polling does not.
  def initialize(event: nil, payload: nil, session: nil, headers: nil, client_id: nil, client: nil, options: {})
    @event     = event
    @payload   = payload
    @session   = session
    @headers   = headers
    @client_id = client_id
    @client    = client
    @options   = options

    @is_web_socket = false
    return if !@client

    @is_web_socket = true

    return if !self.class.instance_variable_get(:@database_connection)

    if ActiveRecord::Base.connected?
      @reused_connection = true
    else
      @reused_connection = false
      ActiveRecord::Base.establish_connection
    end

    restore_session_user
  end

  # A session of the legacy web socket transport is restored once, when the login event is
  #   handled, and is then kept in the web socket server process for the lifetime of the
  #   connection. Its user therefore has to be re-checked for every event: an account that was
  #   deactivated or deleted, locked out by maintenance mode, or whose session record was dropped
  #   in the meantime must no longer be authorized here, just like it is no longer authorized
  #   over HTTP (see ApplicationController::Authenticates#authentication_check_prerequesits).
  def restore_session_user
    return if !@session
    return if !@session['id']

    user = User.lookup(id: @session['id'])

    if !session_user_allowed?(user)
      @session = @session.except('id')
      return
    end

    UserInfo.current_user_id = user.id
  end

  def session_user_allowed?(user)
    return false if !user&.active?
    return false if Auth::SwitchedSession.revoked?(@session['switched_from_user_id'])
    return false if Auth::StoredSession.terminated?(@session['session_id'])

    !Auth::MaintenanceMode.blocks?(user, switched_from_user_id: @session['switched_from_user_id'])
  end

  def self.inherited(subclass)
    super
    subclass.instance_variable_set(:@database_connection, @database_connection)
  end

  def valid_session?
    if !@session
      error = {
        event: 'error',
        data:  {
          state: 'no_session',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    if !@session['id']
      error = {
        event: 'error',
        data:  {
          state: 'no_session_user_id',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    true
  end

  def current_user_id
    if !@session
      error = {
        event: "#{@event}_error",
        data:  {
          state: 'no_session',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    if @session['id'].blank?
      error = {
        event: "#{@event}_error",
        data:  {
          state: 'no_session_user_id',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    @session['id']
  end

  def current_user
    user_id = current_user_id
    return if !user_id

    user = User.find_by(id: user_id)
    if !user
      error = {
        event: "#{event}_error",
        data:  {
          state: 'no_such_user',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    user
  end

  def remote_ip
    # Basic implementation of the algorithm recommended by
    #   https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/X-Forwarded-For#selecting_an_ip_address
    #   because we cannot use Rails' request.remote_ip here (as it runs from websocket server without rack).
    raw_header = @headers&.dig('X-Forwarded-For').presence

    return if !raw_header

    raw_header
      .split(',')
      .map(&:strip)
      .reject { |ip| trusted_proxy?(ip) }
      .last
  end

  def trusted_proxy?(ip)
    Rails.application.config.action_dispatch.trusted_proxies.any? { |proxy| proxy.include?(ip) }
  rescue IPAddr::InvalidAddressError
    false
  end

  def origin
    @headers&.fetch('Origin', nil).presence
  end

  def permission_check(key, event)
    user = current_user
    return if !user

    if !user.permissions?(key)
      error = {
        event: "#{event}_error",
        data:  {
          state: 'no_permission',
        },
      }
      Sessions.send(@client_id, error)
      return
    end
    true
  end

  def log(level, data, client_id = nil)
    return if !@options[:v] && level == 'debug'

    if !client_id
      client_id = @client_id
    end
    # rubocop:disable Rails/Output
    puts "#{Time.now.utc.iso8601}:client(#{client_id}) #{data}"
    # puts "#{Time.now.utc.iso8601}:#{ level }:client(#{ client_id }) #{ data }"
    # rubocop:enable Rails/Output
    # Rails.logger.info "#{Time.now.utc.iso8601}:client(#{client_id}) #{data}"
  end

  def self.database_connection_required
    @database_connection = true
  end

  def destroy
    return if !@is_web_socket
    return if !self.class.instance_variable_get(:@database_connection)
    return if @reused_connection

    ActiveRecord::Base.remove_connection
  end

end
