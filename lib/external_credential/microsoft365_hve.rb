# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# HVE accounts have no mailbox and send over SMTP only; the Microsoft 365 app requests their token (client credentials).
class ExternalCredential::Microsoft365HVE
  CREDENTIAL_NAME = 'microsoft365'.freeze
  SCOPE           = 'https://outlook.office.com/.default'.freeze

  # Valid for the sign-in of the Microsoft 365 channel, but the client credentials grant needs the tenant itself.
  MULTI_TENANT_AUTHORITIES = %w[common organizations consumers].freeze

  # A tenant can shorten the lifetime of its tokens down to ten minutes.
  EXPIRY_MARGIN = 5.minutes

  def self.request_account_to_link(*)
    raise Exceptions::UnprocessableContent, __('This provider has no sign-in.')
  end

  def self.link_account(*)
    raise Exceptions::UnprocessableContent, __('This provider has no sign-in.')
  end

  # @param [String] address of the HVE account
  #
  # @return [Hash] auth options of the channel, see Channel#refresh_xoauth2!
  def self.request_token(address)
    credentials = app_credentials
    tenant      = own_tenant(credentials[:client_tenant]) || Mail::Address.new(address).domain

    token = token_from_microsoft(tenant, credentials)

    {
      provider:      'microsoft365_hve',
      type:          'XOAUTH2',
      client_tenant: tenant,
      access_token:  token['access_token'],
      expires_in:    token['expires_in'],
      created_at:    Time.zone.now,
    }
  end

  # The client credentials grant has no refresh token: a new token replaces the expired one.
  def self.refresh_token(token)
    return token if reusable?(token)

    result = token_from_microsoft(token[:client_tenant], app_credentials)

    token.merge(
      access_token: result['access_token'],
      expires_in:   result['expires_in'],
      created_at:   Time.zone.now,
    )
  end

  def self.reusable?(token)
    token[:created_at] + token[:expires_in].to_i.seconds - EXPIRY_MARGIN > Time.zone.now
  end

  def self.channel_options_outbound(address)
    {
      adapter:       'smtp',
      options:       {
        host:           'smtp.hve.mx.microsoft',
        port:           587,
        user:           address,
        authentication: 'xoauth2',
        ssl_verify:     true,
      },
      internal_only: true,
    }
  end

  # Read on every request, so that a new client secret of the app takes effect without a new setup.
  def self.app_credentials
    credentials = ExternalCredential.find_by(name: CREDENTIAL_NAME)&.credentials.to_h.symbolize_keys
    raise Exceptions::UnprocessableContent, __('No Microsoft 365 app configured!') if credentials[:client_id].blank? || credentials[:client_secret].blank?

    credentials
  end

  def self.own_tenant(client_tenant)
    return if client_tenant.blank? || MULTI_TENANT_AUTHORITIES.include?(client_tenant.downcase)

    client_tenant
  end

  def self.token_from_microsoft(tenant, credentials)
    uri = URI::HTTPS.build(host: 'login.microsoftonline.com', path: "/#{tenant}/oauth2/v2.0/token")

    response = UserAgent.post(uri.to_s, {
                                client_id:     credentials[:client_id],
                                client_secret: credentials[:client_secret],
                                scope:         SCOPE,
                                grant_type:    'client_credentials',
                              })

    result = parse_response(response.body)
    return result if response.code.to_i == 200 && result['access_token'].present?

    Rails.logger.error "Microsoft 365 HVE token request failed! (code: #{response.code}, error: #{result['error']}, #{result['error_description']})"
    raise Exceptions::UnprocessableContent, result['error_description'].presence || "Request failed! (code: #{response.code})"
  end

  def self.parse_response(body)
    JSON.parse(body.presence || '{}')
  rescue JSON::ParserError
    {}
  end

  private_class_method :reusable?, :app_credentials, :own_tenant, :token_from_microsoft, :parse_response
end
