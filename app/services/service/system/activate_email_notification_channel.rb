# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::System::ActivateEmailNotificationChannel < Service::Base
  attr_reader :channel

  # Make one Email Notification channel the only active one
  #
  # @param [Channel] channel of the delivery method to send notifications with
  def initialize(channel:)
    @channel = channel
  end

  def execute
    # The mailer sends through whichever active channel it finds first, so there must be exactly one.
    ActiveRecord::Base.transaction do
      Channel
        .in_area('Email::Notification')
        .where.not(id: channel.id)
        .where(active: true)
        .find_each { it.update!(active: false) }

      channel.update!(active: true, status_out: 'ok', last_log_out: nil)
    end

    channel
  end
end
