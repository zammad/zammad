# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Channel < ApplicationModel
  include Channel::Area::Whatsapp
  include CanSensitiveAssets
  include HasAuditLogs

  self.audit_log_name_attribute = :area
  self.audit_log_attributes_ignored = %i[status_in status_out last_log_in last_log_out preferences]

  SENSITIVE_FIELDS = [
    # Classic Email (IMAP, POP3, SMTP with the plain text password)
    'options.inbound.options.password', 'options.outbound.options.password',

    # XOAUTH2 email (Google, Microsoft IMAP&Graph)
    # options.auth.access_token is also used for Facebhook (non-email)
    'options.auth.access_token', 'options.auth.refresh_token', 'options.auth.id_token', 'options.auth.client_secret',

    # Facebook page tokens, stored as an array of hashes
    'options.pages[].access_token',

    # SMS (MessageBird, Massenversand, Twilio, and Esendex)
    'options.token', 'options.api_key',

    # Telegram
    'options.api_token',

    # Whatsapp
    'options.access_token', 'options.app_secret',
  ].freeze

  belongs_to :group, optional: true

  store :options
  store :preferences

  scope :active, -> { where(active: true) }
  scope :in_area, ->(area) { where(area: area) }
  scope :fetchable, -> { where('area LIKE ?', '%::Account') }

  validates_with Validations::ChannelEmailAccountUniquenessValidator

  after_create   :email_address_check
  after_update   :email_address_check
  after_destroy  :email_address_check

  # rubocop:disable Style/ClassVars
  @@channel_stream = {}
  @@channel_stream_started_till_at = {}
# rubocop:enable Style/ClassVars

=begin

fetch all accounts

  Channel.fetch

=end

  def self.fetch
    active.fetchable.each(&:fetch)
  end

  # Enqueue channels for asynchronous fetching
  # Only channels that were not updated recently are enqueued.
  # This method does not check wether a channel was recently fetched or not.
  # It relies on Scheduler to call it at appropriate intervals.
  # Change period in Scheduler to adjust fetch frequency.
  def self.fetch_async
    active.fetchable.each { ChannelFetchJob.perform_later(it) }
  end

=begin

fetch one account

  channel = Channel.where(area: 'Email::Account').first
  channel.fetch

=end

  def fetch(force = false)
    adapter, = driver_config(:inbound)

    refresh_xoauth2!

    # Read after the refresh, which takes over the stored options.
    adapter, adapter_options = driver_config(:inbound)

    driver_class    = self.class.driver_class(adapter)
    driver_instance = driver_class.new
    return if !force && !driver_instance.fetchable?(self)

    result = driver_instance.fetch(adapter_options, self)
    self.status_in   = result[:result]
    self.last_log_in = result[:notice]
    preferences[:last_fetch] = Time.zone.now
    save!
    true
  rescue => e
    mark_as_error(e, adapter)

    preferences[:last_fetch] = Time.zone.now
    save!
    false
  end

=begin

send via account

  channel = Channel.where(area: 'Email::Account').first
  channel.deliver(params, notification)

=end

  def deliver(params, notification = false)
    adapter, = driver_config(:outbound)

    # No fetch loop renews the token of a notification channel, and it also sends from web requests.
    refresh_xoauth2!(force: area == 'Email::Notification')

    # Read after the refresh, which takes over the stored options.
    adapter, adapter_options = driver_config(:outbound)

    driver_class    = self.class.driver_class(adapter)
    driver_instance = driver_class.new
    result = driver_instance.deliver(adapter_options, params, notification)
    self.status_out   = 'ok'
    self.last_log_out = ''
    save!

    result
  rescue => e
    handle_delivery_error!(e, adapter)
  end

  def handle_delivery_error!(error, adapter)
    if error.respond_to?(:retryable?) && error.retryable?
      self.status_out = 'ok'
      self.last_log_out = ''
    else
      mark_as_error(error, adapter, direction: :out)
    end

    save!

    raise DeliveryError.new(mark_as_error_message(adapter, error), error)
  end

=begin

process via account

  channel = Channel.where(area: 'Email::Account').first
  channel.process(params)

=end

  def process(params)
    adapter         = options[:adapter]
    adapter_options = options
    if options[:inbound] && options[:inbound][:adapter]
      adapter         = options[:inbound][:adapter]
      adapter_options = options[:inbound][:options]
    end
    result = nil
    begin
      driver_class    = self.class.driver_class(adapter)
      driver_instance = driver_class.new
      result = driver_instance.process(adapter_options, params, self)
      self.status_in   = 'ok'
      self.last_log_in = ''
      save!
    rescue => e
      message = mark_as_error(e, adapter)
      save!
      raise e, message
    end
    result
  end

=begin

load channel driver and return class

  klass = Channel.driver_class('Imap')

=end

  def self.driver_class(adapter)
    "::Channel::Driver::#{adapter.to_classname}".constantize
  end

=begin

get instance of channel driver

  channel.driver_instance

=end

  def driver_instance
    self.class.driver_class(options[:adapter])
  end

  def refresh_xoauth2!(force: false)
    return if options.dig(:auth, :type) != 'XOAUTH2'
    return if !force && ApplicationHandleInfo.current == 'application_server'

    return renew_xoauth2_token if new_record?

    # Processes that renew at once would each store their own answer, which can carry a new refresh token.
    #   Behind the row lock the next one finds the token that the first one stored.
    transaction do
      # All of them, or a record loaded before a new sign-in stores its old mailbox next to the new token.
      self.options = self.class.lock.find(id).options

      renew_xoauth2_token

      # the automatic token refresh is not an admin action and must not flood the audit log (#6402)
      AuditLog.suspend { save! }
    end
  rescue => e
    logger.error e
    raise XOAuth2RefreshError, "Failed to refresh XOAUTH2 access_token of provider '#{options[:auth][:provider]}': #{e.message}"
  end

  # Marks the channel as experiencing issues
  # Also writes a log entry with the error message
  #
  # @param adapter [Class, nil] The adapter class
  # @param error [Exception, nil] The error that occured
  # @param message [String, nil] Optional custom error message
  # @param direction [Symbol] The direction of communication when the error occured, either :in or :out
  def mark_as_error(error, adapter, message: nil, direction: :in)
    message ||= mark_as_error_message(adapter, error)

    logger.error message
    logger.error error

    self["status_#{direction}"] = 'error'
    self["last_log_#{direction}"] = message

    message
  end

  private

  def email_address_check

    # reset non existing channel_ids
    EmailAddress.channel_cleanup
  end

  def mark_as_error_message(adapter, e)
    "#{adapter.to_classname}: #{e.message} (#{e.class})"
  end

  def driver_config(direction)
    config = options[direction]
    return [config[:adapter], config[:options]] if config && config[:adapter]

    [options[:adapter], options]
  end

  def renew_xoauth2_token
    result = ExternalCredential.refresh_token(options[:auth][:provider], options[:auth])

    options[:auth]                          = result
    options[:inbound][:options][:password]  = result[:access_token] if options[:inbound].present?
    options[:outbound][:options][:password] = result[:access_token]
  end

  # Raised when the access token of an XOAUTH2 channel can not be renewed,
  #   which makes the channel unusable until an admin reconnects it. Kept a
  #   RuntimeError for backwards compatibility.
  class XOAuth2RefreshError < RuntimeError; end

  class DeliveryError < StandardError
    attr_reader :original_error

    def initialize(message, original_error)
      super(message)

      @original_error = original_error
    end

    def retryable?
      return true if !original_error.respond_to?(:retryable?)

      original_error.retryable?
    end
  end
end
