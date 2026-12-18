# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class LongPollingController < ApplicationController
  skip_before_action :session_update # prevent race conditions
  prepend_before_action :authentication_check_only
  before_action :verify_session_authentication

  # POST /api/v1/message_send
  def message_send
    new_connection = false

    # check client id
    client_id = client_id_verify
    if !client_id
      new_connection = true
      client_id = client_id_gen
      log 'new client connection', client_id
    end
    # An empty hash is a valid value here, which expect would reject.
    data = params['data'].permit!.to_h # rubocop:disable Rails/StrongParametersExpect
    session_data = {}
    if current_user&.id
      session_data = {
        'id'         => current_user.id,
        # The stored id, so that ending the session logs this client out (see User::TerminatesSessions).
        'session_id' => session.id.private_id,
      }
    end

    if data['event'] == 'login'
      Sessions.create(client_id, session_data, { type: 'ajax' })
    elsif data['event']
      message = Sessions::Event.run(
        event:     data['event'],
        payload:   data,
        session:   session_data,
        client_id: client_id,
        options:   {},
      )
      if message
        Sessions.send(client_id, message)
      end
    else
      log "unknown message '#{data.inspect}'", client_id
    end

    if new_connection
      result = { client_id: client_id }
      render json: result
      return
    end
    render json: {}
  end

  # POST /api/v1/message_receive
  def message_receive

    # check client id
    client_id = client_id_verify
    raise Exceptions::UnprocessableContent, __('Invalid client_id received!') if !client_id

    # Messages are delivered only as long as the client keeps this identity: a sign-out logs it out
    #   without removing it, and a client without a user passes the check of its owner.
    identity = Sessions.get(client_id)&.dig(:user)
    client_identity_verify!(identity)
    session_binding_verify!(identity)

    # check queue to send
    begin
      # update last ping
      4.times do
        sleep 0.25
      end
      # sleep 1
      Sessions.touch(client_id) # rubocop:disable Rails/SkipsModelValidations

      # set max loop time to 24 sec. because of 30 sec. timeout of mod_proxy
      count = 3
      if Rails.env.production?
        count = 12
      end
      loop do
        count -= 1

        # The session may have been removed, logged out or bound to another user while this request was waiting.
        client_identity_verify!(identity)

        queue = Sessions.queue(client_id)
        client_identity_verify!(identity)

        if queue && queue[0]
          stored_session_verify!(identity)

          logger.debug { "send #{queue.inspect} to #{client_id}" }
          render json: queue
          return
        end
        8.times do
          sleep 0.25
        end
        # sleep 2
        next if !count.zero?

        client_identity_verify!(identity)

        render json: { event: 'pong' }
        return
      end
    rescue
      raise Exceptions::UnprocessableContent, __('Invalid client_id in receive loop!')
    end
  end

  private

  def verify_session_authentication
    return if @_auth_type.blank? || @_auth_type == 'session'

    raise Exceptions::Forbidden, __('Only session based authentication is supported!')
  end

  def client_id_gen
    SecureRandom.uuid
  end

  def client_id_verify
    return if !params[:client_id]

    cid = params[:client_id].to_s
    return if !Sessions.valid_client_id?(cid)

    session_data = Sessions.get(cid)
    return if !session_data

    # Sessions of websocket connections are served by the websocket server only.
    return if session_data.dig(:meta, :type) == 'websocket'

    stored_user_id = session_data.dig(:user, 'id')
    return if stored_user_id && current_user&.id != stored_user_id.to_i

    cid
  end

  def client_identity_verify!(identity)
    raise Exceptions::UnprocessableContent, __('Invalid client_id in receive loop!') if !client_id_verify || Sessions.get(params[:client_id].to_s)&.dig(:user) != identity
  end

  # A client registered with its user alone, before the session was carried along, cannot be
  #   logged out by a sign-out. The error makes the browser register a new one.
  def session_binding_verify!(identity)
    return if identity&.dig('id').blank? || identity['session_id'].present?

    raise Exceptions::UnprocessableContent, __('Invalid client_id received!')
  end

  # The client is logged out only after its stored session has been removed (see
  #   User::TerminatesSessions), and only a client of this very session gets its messages.
  def stored_session_verify!(identity)
    session_id = identity&.dig('session_id')
    return if session_id.blank?
    return if session_id == session.id&.private_id && !Auth::StoredSession.terminated?(session_id)

    raise Exceptions::UnprocessableContent, __('Invalid client_id in receive loop!')
  end

  def log(data, client_id = '-')
    logger.info "client(#{client_id}) #{data}"
  end
end
