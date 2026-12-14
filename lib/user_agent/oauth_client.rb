# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The OAuth requests every integration makes, without knowing a provider: endpoints, parameters and UserAgent's options,
# the address guard included, are the caller's, so a refusal by the guard is not caught.
class UserAgent::OAuthClient
  # An authorization server answers with these during an outage, at any status; the grant is not refused by them.
  TRANSIENT_ERRORS = %w[server_error temporarily_unavailable].freeze

  # The fixed codes of a token request's answer (RFC 6749 section 5.2, RFC 8707 section 2): unlike a description or an
  #   unknown code, they cannot echo what the request sent.
  ERROR_CODES = (%w[invalid_request invalid_client invalid_grant unauthorized_client unsupported_grant_type invalid_scope invalid_target] + TRANSIENT_ERRORS).freeze

  # Carries what the caller needs to tell its admin or its log, never the request or its secrets.
  #
  # @!attribute status [Integer] the HTTP status, 0 where no answer arrived
  # @!attribute oauth_error [Object, nil] the `error` of the answer, as sent
  # @!attribute oauth_error_description [Object, nil] the `error_description` of the answer, as sent
  # @!attribute answer [Object, nil] the answer's parsed body; it may hold tokens, so it never goes into a message
  class Error < StandardError
    attr_reader :status, :oauth_error, :oauth_error_description, :answer

    def initialize(message, status:, answer: nil)
      super(message)

      @status                  = status
      @answer                  = answer
      @oauth_error             = answer['error'] if answer.is_a?(Hash)
      @oauth_error_description = answer['error_description'] if answer.is_a?(Hash)
    end
  end

  # The authorization server refused the request with an OAuth error (RFC 6749 section 5.2).
  class RefusedError < Error; end

  # No answer, a failure that is no refusal, or a body that is no JSON object: the grant may still be valid.
  class UnavailableError < Error; end

  # A successful answer that is no token answer of RFC 6749 section 5.1.
  #
  # @!attribute member [String] the member that is missing or invalid
  class InvalidAnswerError < Error
    attr_reader :member

    def initialize(message, member:, **)
      super(message, **)

      @member = member
    end
  end

  # @!attribute expires_in [Integer, nil] seconds, none where the authorization server does not say
  # @!attribute answer [Hash] the answer as received, with members the other attributes do not name
  Tokens = Struct.new(:access_token, :token_type, :expires_in, :refresh_token, :scope, :answer, keyword_init: true) do
    # The answer to store over the old tokens: one without a new refresh token leaves the old one valid (RFC 6749
    #   section 6), and a refresh token that is null or empty would replace it.
    #
    # @return [Hash]
    def renewal
      refresh_token.present? ? answer : answer.except('refresh_token')
    end
  end

  PKCE = Struct.new(:code_verifier, :code_challenge, keyword_init: true)

  # A fresh pair for each authorization; the verifier stays with the caller until the code is exchanged.
  #
  # @return [PKCE]
  def self.pkce
    code_verifier = SecureRandom.urlsafe_base64(64)

    PKCE.new(code_verifier:, code_challenge: code_challenge(code_verifier))
  end

  def self.code_challenge(code_verifier)
    Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)
  end

  # The URL a browser is sent to; no request is made. The parameters follow the endpoint's own query, as given and in
  #   their order: a parameter that is nil is a name without a value, so a caller leaves out what it does not send.
  #
  # @return [String]
  # @raise [URI::Error] for an endpoint that is no URI
  def self.authorization_url(endpoint, params)
    uri = URI.parse(endpoint)
    uri.query = [uri.query.presence, URI.encode_www_form(params).presence].compact.join('&').presence

    uri.to_s
  end

  # Exchanges the code of the callback for tokens (RFC 6749 section 4.1.3).
  #
  # @param params [Hash] the request's other parameters, as the integration sends them; the grant type and the code
  #   are this method's
  # @param ** UserAgent's options for the request
  # @return [Tokens]
  # @raise [Error]
  def self.exchange_code(endpoint, code:, params: {}, **)
    token_request(endpoint, params.stringify_keys.merge('grant_type' => 'authorization_code', 'code' => code), **)
  end

  # Exchanges a refresh token for new tokens (RFC 6749 section 6).
  #
  # @see .exchange_code
  def self.refresh(endpoint, refresh_token:, params: {}, **)
    token_request(endpoint, params.stringify_keys.merge('grant_type' => 'refresh_token', 'refresh_token' => refresh_token), **)
  end

  # Asks for a token of the client itself (RFC 6749 section 4.4); the answer has no refresh token.
  #
  # @see .exchange_code
  def self.client_credentials(endpoint, params: {}, **)
    token_request(endpoint, params.stringify_keys.merge('grant_type' => 'client_credentials'), **)
  end

  # A form POST to the token endpoint with the parameters as given: a parameter that is nil is sent as a name without a
  #   value, so a caller leaves out what it does not send. A redirect is no usable answer, whatever the caller asks.
  #
  # @see .exchange_code
  def self.token_request(endpoint, params, **options)
    # Never logged, dumped or redirected: token requests carry codes, secrets and tokens.
    result = UserAgent.post(endpoint, params, options.except(:log, :json, :debug).merge(do_not_follow_redirects: true))

    tokens(result, parse_json(result))
  end

  class << self
    private

    def tokens(result, answer)
      status = result.code.to_i
      raise UnavailableError.new(no_answer(result), status:) if status.zero?
      raise UnavailableError.new("The authorization server answered with HTTP #{status} and no JSON object.", status:) if !answer.is_a?(Hash)
      raise RefusedError.new("The authorization server refused the request with HTTP #{status}.", status:, answer:) if refusal?(status, answer)
      raise UnavailableError.new("The authorization server answered with HTTP #{status}.", status:, answer:) if !result.success? || answer['error'].present?

      checked_tokens(status, answer)
    end

    # The transport's own message can quote bytes of the answer, a token among them.
    def no_answer(result)
      return 'The authorization server answered with a redirect, which a token request does not follow.' if result.exception_class == UserAgent::RedirectNotAllowedError # rubocop:disable Zammad/DetectTranslatableString
      return 'The token request got no usable answer.' if result.exception_class.nil? # rubocop:disable Zammad/DetectTranslatableString

      "The token request got no usable answer (#{result.exception_class.name})."
    end

    def refusal?(status, answer)
      answer['error'].present? && status < 500 && TRANSIENT_ERRORS.exclude?(answer['error'])
    end

    def checked_tokens(status, answer)
      member, message = invalid_member(answer)
      raise InvalidAnswerError.new(message, member:, status:, answer:) if member

      Tokens.new(
        access_token:  answer['access_token'],
        token_type:    answer['token_type'],
        expires_in:    seconds(answer['expires_in']),
        refresh_token: answer['refresh_token'],
        scope:         answer['scope'],
        answer:,
      )
    end

    # The checks RFC 6749 section 5.1 asks of every token answer; a member that is null counts as not sent.
    def invalid_member(answer)
      return ['access_token', 'The authorization server answered without an access token.'] if answer['access_token'].blank? # rubocop:disable Zammad/DetectTranslatableString
      return ['token_type', 'The authorization server answered without a token type.'] if answer['token_type'].blank? # rubocop:disable Zammad/DetectTranslatableString

      member = %w[access_token token_type refresh_token scope].find { |key| !answer[key].nil? && !answer[key].is_a?(String) }
      return [member, "The authorization server answered with an invalid #{member.humanize(capitalize: false)}."] if member

      return ['expires_in', 'The authorization server answered with an invalid expiry.'] if !valid_expiry?(answer['expires_in']) # rubocop:disable Zammad/DetectTranslatableString

      nil
    end

    def valid_expiry?(value)
      return true if value.nil? || value == ''

      seconds(value)&.negative? == false
    end

    # @return [Integer, nil] none where none was sent or the value is no integer of base 10
    def seconds(value)
      case value
      when Integer then value
      when String then Integer(value, 10, exception: false)
      end
    end

    def parse_json(result)
      body = result.body.to_s.dup.force_encoding('UTF-8')
      return if !body.valid_encoding?

      JSON.parse(body)
    rescue JSON::ParserError
      nil
    end
  end
end
