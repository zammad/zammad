# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ExternalCredentialsController < ApplicationController
  include ExternalCredential::SensitiveAttributes

  prepend_before_action :authenticate_and_authorize!

  def index
    model_index_render(ExternalCredential, params)
  end

  def show
    model_show_render(ExternalCredential, params)
  end

  def create
    model_create_render(ExternalCredential, params)
  end

  def update
    model_update_render(ExternalCredential, params)
  end

  def destroy
    model_destroy_render(ExternalCredential, params)
  end

  def app_verify
    render json: { attributes: ExternalCredential.app_verify(params.permit!.to_h) }, status: :ok
  rescue => e
    logger.error e
    render json: { error: e.message }, status: :ok
  end

  def link_account
    provider = params.expect(:provider).downcase
    check_notification_target(provider)

    attributes = ExternalCredential.request_account_to_link(provider, params.merge(notification: notification_target?))
    session[:request_token] = attributes[:request_token]
    session[:code_verifier] = attributes[:code_verifier]
    session[:channel_id] = params[:channel_id]
    session[:shared_mailbox] = params[:shared_mailbox]
    session[:notification] = notification_target?
    redirect_to attributes[:authorize_url], allow_other_host: true
  end

  def callback
    provider = params.expect(:provider).downcase
    channel = ExternalCredential.link_account(provider, session[:request_token], link_params)
    return redirect_to(channel), allow_other_host: true if channel.instance_of?(String)
    return redirect_to(app_url(provider, "notification/#{channel.id}"), allow_other_host: true) if session[:notification]

    redirect_to app_url(provider, channel.id), allow_other_host: true
  rescue Exceptions::UnprocessableContent => e
    raise if !session[:notification]

    redirect_to notification_failed_url(provider, e.message), allow_other_host: true
  ensure
    reset_link_session
  end

  private

  def reset_link_session
    session[:request_token]  = nil
    session[:code_verifier]  = nil
    session[:channel_id]     = nil
    session[:shared_mailbox] = nil
    session[:notification]   = nil
  end

  def link_params
    params.permit!.to_h.merge(channel_id: session[:channel_id], shared_mailbox: session[:shared_mailbox], code_verifier: session[:code_verifier], notification: session[:notification])
  end

  def check_notification_target(provider)
    return if !notification_target?

    raise Exceptions::Forbidden if Setting.get('system_online_service')
    raise Exceptions::UnprocessableContent, __('This provider cannot be used for notification delivery.') if !ExternalCredential.notification_delivery?(provider)
  end

  def notification_target?
    params[:target] == 'notification'
  end

  def callback_url(provider)
    ExternalCredential.callback_url(provider)
  end

  def app_url(provider, channel_id)
    ExternalCredential.app_url(provider, channel_id)
  end

  # The admin can act on the reason, e.g. a mailbox that may not send, so the channel page shows it.
  def notification_failed_url(provider, reason)
    app_url(provider, "error/notification_failed/param/#{CGI.escapeURIComponent(reason)}")
  end
end
