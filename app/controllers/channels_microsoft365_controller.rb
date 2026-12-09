# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ChannelsMicrosoft365Controller < ApplicationController
  include CanXoauth2EmailChannel

  prepend_before_action :authenticate_and_authorize!

  def area
    'Microsoft365::Account'.freeze
  end

  def external_credential_name
    'microsoft365'.freeze
  end

  def enable
    channel = Channel.find_by(id: params[:id], area: 'Microsoft365::Account')
    channel.active = true
    channel.save!
    render json: {}
  end

  def disable
    channel = Channel.find_by(id: params[:id], area: 'Microsoft365::Account')
    channel.active = false
    channel.save!
    render json: {}
  end

  def destroy
    channel = Channel.find_by(id: params[:id], area: 'Microsoft365::Account')
    email   = EmailAddress.find_by(channel_id: channel.id)
    email&.destroy!
    channel.destroy!
    render json: {}
  end

  # HVE has no browser sign-in: the app of this channel requests the token of the HVE account itself.
  def notification_hve
    raise Exceptions::Forbidden if Setting.get('system_online_service')

    address = params.expect(:address).to_s.strip
    raise Exceptions::UnprocessableContent, __('Please enter a valid email address.') if !EmailAddressValidation.new(address).valid?

    channel = Service::System::ConnectEmailNotificationProvider.execute(
      provider:     'microsoft365_hve',
      outbound:     ExternalCredential::Microsoft365HVE.channel_options_outbound(address),
      auth:         ExternalCredential::Microsoft365HVE.request_token(address),
      test_address: params.expect(:test_address),
    )

    render json: { notification_channel_id: channel.id }
  end

  def rollback_migration
    channel = Channel.find_by(id: params[:id], area:)
    raise __('Failed to find backup on channel!') if !channel.options[:backup_imap_classic]

    channel.update!(channel.options[:backup_imap_classic][:attributes])
    render json: {}
  end
end
