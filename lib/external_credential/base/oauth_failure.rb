# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The texts of a failed token request, as the email channels and Exchange show them.
#
# A provider can echo a credential in any text of its answer, so no text is passed on: only an error code it is known
#   to send and the identifiers that can be extracted from the answer and checked one by one.
module ExternalCredential::Base::OAuthFailure
  # Stands in for a value of the answer that is not passed on.
  WITHHELD = '[withheld]'.freeze

  GUID       = %r{\h{8}-\h{4}-\h{4}-\h{4}-\h{12}}
  TIMESTAMP  = %r{\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?Z}
  AADSTS     = %r{\bAADSTS\d{5,7}\b}
  MAX_CODES  = 10

  # Microsoft names these in its description, one to a line or in a row.
  DESCRIBED = {
    'trace_id'       => %r{\bTrace ID: (#{GUID})(?![\h-])},
    'correlation_id' => %r{\bCorrelation ID: (#{GUID})(?![\h-])},
    'timestamp'      => %r{\bTimestamp: (#{TIMESTAMP})(?!\S)},
  }.freeze

  STRICT = {
    'trace_id'       => %r{\A#{GUID}\z},
    'correlation_id' => %r{\A#{GUID}\z},
    'timestamp'      => %r{\A#{TIMESTAMP}\z},
  }.freeze

  # Microsoft's own labels, as in its description.
  LABELS = {
    'trace_id'       => 'Trace ID', # rubocop:disable Zammad/DetectTranslatableString
    'correlation_id' => 'Correlation ID', # rubocop:disable Zammad/DetectTranslatableString
    'timestamp'      => 'Timestamp',
  }.freeze

  # @param error [UserAgent::OAuthClient::Error]
  # @return [String]
  def self.message(error)
    return error.message if error.is_a?(UserAgent::OAuthClient::InvalidAnswerError)

    code = error_code(error)
    return ["Request failed! ERROR: #{code}", diagnostic(error)&.then { "(#{it})" }].compact.join(' ') if code

    # Without an answer the text names no reason, a refused redirect included, so the log keeps it.
    Rails.logger.error "OAuth token request failed: #{error.message}" if error.status.zero?

    "Request failed! (code: #{error.status})"
  end

  # A sign-in names a member its answer lacks, as its own check of the answer does.
  #
  # @see .message
  def self.sign_in_message(error)
    return "No #{error.member} for authorization request found!" if missing_member?(error)

    message(error)
  end

  def self.missing_member?(error)
    error.is_a?(UserAgent::OAuthClient::InvalidAnswerError) && error.answer.is_a?(Hash) && error.answer[error.member].blank?
  end

  # @return [String, nil] a code of UserAgent::OAuthClient::ERROR_CODES, or WITHHELD for any other; none where there is none
  def self.error_code(error)
    return if error.oauth_error.blank?

    UserAgent::OAuthClient::ERROR_CODES.include?(error.oauth_error) ? error.oauth_error : WITHHELD
  end

  # What can be told of the failure besides its code: Microsoft's AADSTS codes, trace and correlation IDs and timestamp,
  #   or WITHHELD where the answer describes the failure only in its own words; none where it does not describe it.
  #
  # @return [String, nil]
  def self.diagnostic(error)
    fields = identifiers(error)
    parts  = [fields['aadsts']&.join(', '), *LABELS.filter_map { |key, label| "#{label}: #{fields[key]}" if fields[key] }].compact
    return parts.join(', ') if parts.any?

    WITHHELD if answer(error)['error_description'].present?
  end

  # @param members [Array<String>] the members of the answer that name the failure
  # @return [Hash] each member present in the answer, with its checked value or WITHHELD
  def self.logged_answer(error, members)
    fields = identifiers(error)

    answer(error).slice(*members).to_h do |key, _value|
      value = case key
              when 'error' then error_code(error)
              when 'error_description' then diagnostic(error)
              else fields[key]
              end

      [key, value || WITHHELD]
    end
  end

  def self.identifiers(error)
    answer      = answer(error)
    description = answer['error_description'].is_a?(String) ? answer['error_description'] : ''

    fields = STRICT.keys.index_with { |key| identifier(answer, description, key) }
    fields['aadsts']      = description.scan(AADSTS).uniq.first(MAX_CODES).presence
    fields['error_codes'] = answer['error_codes'] if error_codes?(answer['error_codes'])
    fields.compact
  end

  # The answer's own member where it is valid, else the one its description names.
  def self.identifier(answer, description, key)
    [answer[key], description[DESCRIBED[key], 1]].find { |candidate| valid_identifier?(candidate, key) }
  end

  def self.valid_identifier?(value, key)
    value.is_a?(String) && value.match?(STRICT[key]) && (key != 'timestamp' || valid_time?(value))
  end

  def self.error_codes?(value)
    value.is_a?(Array) && value.all?(Integer) && value.size.between?(1, MAX_CODES)
  end

  def self.valid_time?(value)
    Time.iso8601(value.tr(' ', 'T')).present?
  rescue ArgumentError
    false
  end

  def self.answer(error)
    error.answer.is_a?(Hash) ? error.answer : {}
  end

  private_class_method :identifiers, :identifier, :valid_identifier?, :error_codes?, :valid_time?, :answer
end
