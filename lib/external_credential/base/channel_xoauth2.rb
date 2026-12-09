# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ExternalCredential::Base::ChannelXoauth2
  def self.channel_area
    raise NotImplementedError
  end

  def self.provider_name
    name.demodulize.underscore
  end

  def self.notification_delivery?
    true
  end

  # A refused sign-in is an answer for the admin, even an unreadable one like the error page of a gateway.
  def self.authorize_tokens_result(response)
    result = begin
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      nil
    end
    return result if result.is_a?(Hash)

    raise Exceptions::UnprocessableContent, "Request failed! (code: #{response.code})"
  end

  def self.update_client_secret(previous_client_secret, current_client_secret)
    Channel.in_area(channel_area).find_each do |channel|
      update_channel_client_secret(channel, previous_client_secret, current_client_secret)
    end

    notification_channels.each do |channel|
      update_channel_client_secret(channel, previous_client_secret, current_client_secret)
    end

    true
  end

  # The sign-in for notification delivery stores the app credentials like an account channel, outside of channel_area.
  def self.notification_channels
    Channel
      .in_area('Email::Notification')
      .select { it.options.dig(:auth, :provider) == provider_name }
  end

  def self.update_channel_client_secret(channel, previous_client_secret, current_client_secret)
    channel_client_secret = channel.options.dig(:auth, :client_secret)
    return if channel_client_secret.blank?
    return if channel_client_secret != previous_client_secret

    channel.options[:auth][:client_secret] = current_client_secret
    channel.save!
  end
end
