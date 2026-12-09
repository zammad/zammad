# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::System::ConnectEmailNotificationProvider < Service::Base
  attr_reader :provider, :outbound, :auth, :test_address

  # Send notifications through a mailbox the admin signed in to at an email provider
  #
  # @param [String] provider name of the external credential, e.g. google
  # @param [Hash] outbound adapter and options of the provider's delivery
  # @param [Hash] auth tokens and app credentials of the sign-in, see Channel#refresh_xoauth2!
  # @param [String] test_address recipient of the test mail for a server which delivers to internal recipients only
  #
  # @return [Channel] the active Email Notification channel of the provider
  def initialize(provider:, outbound:, auth:, test_address: nil)
    @provider     = provider
    @outbound     = outbound.deep_dup.with_indifferent_access
    @auth         = auth
    @test_address = test_address.to_s.strip.presence
  end

  def execute
    raise Exceptions::Forbidden if Setting.get('system_online_service')

    outbound[:options][:password] = auth[:access_token]

    verify!

    channel.options = { outbound:, auth: }

    # Together, or notifications go out with a sender that the provider refuses for this mailbox.
    ActiveRecord::Base.transaction do
      channel.save!
      Service::System::ActivateEmailNotificationChannel.execute(channel:)

      # Last, because the cache of the settings does not follow a rollback.
      Setting.set('notification_sender', mailbox_sender) if !sender_accepted?
    end

    channel
  end

  private

  # Before anything is saved, so that a mailbox that may not send leaves the current delivery in place.
  def verify!
    raise Exceptions::UnprocessableContent, __('Please enter a valid email address.') if test_address && !EmailAddressValidation.new(test_address).valid?

    @sender_accepted = probe(Setting.get('notification_sender'))[:result] == 'ok'
    return if sender_accepted?

    result = probe(mailbox_address)
    return if result[:result] == 'ok'

    raise Exceptions::UnprocessableContent, failure_message(result)
  end

  def sender_accepted?
    @sender_accepted
  end

  def probe(sender)
    EmailHelper::Probe.outbound(outbound.deep_dup, sender, system_bcc: false, recipient: test_address)
  end

  # The summary alone does not say why a mailbox may not send, right after a sign-in that worked.
  def failure_message(result)
    summary = result[:message_human].presence
    reply   = result[:message].to_s.strip.presence
    return summary || reply if !summary || !reply

    "#{summary} (#{reply})"
  end

  def mailbox_address
    outbound[:options][:shared_mailbox].presence || outbound[:options][:user]
  end

  # The product name stays a reference, so the sender follows a later rename.
  def mailbox_sender
    "\#{config.product_name} <#{mailbox_address}>"
  end

  def channel
    @channel ||= existing_channel || Channel.new(
      area:          'Email::Notification',
      active:        false,
      preferences:   { online_service_disable: true },
      created_by_id: 1,
      updated_by_id: 1,
    )
  end

  def existing_channel
    Channel
      .in_area('Email::Notification')
      .find { it.options.dig(:auth, :provider) == provider }
  end
end
