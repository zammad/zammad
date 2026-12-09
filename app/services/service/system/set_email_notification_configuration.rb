# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::System::SetEmailNotificationConfiguration < Service::Base
  attr_reader :adapter, :new_configuration, :internal_only

  # Setup Email Notification channel configuration
  #
  # @param [String] adapter sendmail or smtp
  # @param [Hash] new_configuration email server configuration, empty unless adapter is smtp
  # @option new_configuration [String] :host SMTP server address
  # @option new_configuration [String] :port SMTP server port
  # @option new_configuration [Boolean] :ssl Wether SMTP ses TLS/SSL
  # @option new_configuration [String] :user login of SMTP server
  # @option new_configuration [String] :password of SMTP server
  # @option new_configuration [Boolean] :ssl_verify Wether SSL verification is performed
  # @param [Boolean] internal_only whether the server was verified with a recipient of the admin's choice
  def initialize(adapter:, new_configuration:, internal_only: false)
    @adapter           = adapter
    @new_configuration = new_configuration
    @internal_only     = internal_only
  end

  def execute
    # Every delivery method has an Email::Notification channel of its own, which keeps its setup while another one is active.
    ActiveRecord::Base.transaction do
      Channel
        .where(area: 'Email::Notification')
        .each { update_single_channel(it) }
    end

    true
  end

  private

  def update_single_channel(channel)
    # A channel signed in at a provider also sends over SMTP, but it is a delivery method of its own.
    is_matching_adapter = channel.options.dig(:auth, :provider).blank? && adapter.casecmp?(channel.options.dig(:outbound, :adapter))

    channel.active = is_matching_adapter

    if is_matching_adapter
      channel.options = {
        outbound: {
          adapter:       adapter,
          options:       new_configuration,
          internal_only: internal_only,
        },
      }

      channel.status_out   = 'ok'
      channel.last_log_out = nil
    end

    channel.save!
  end
end
