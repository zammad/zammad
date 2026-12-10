# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Channel::Driver::Sms::Esendex
  NAME    = 'sms/esendex'.freeze
  API_URL = 'https://api.esendex.de/v2/messages'.freeze

  def deliver(options, attr, *)
    Rails.logger.info "Sending SMS to recipient #{attr[:recipient]}"

    return true if Setting.get('import_mode')

    Rails.logger.info "Backend sending Esendex SMS to #{attr[:recipient]}"
    send_create(options, attr)

    true
  end

  def send_create(options, attr)
    return if Setting.get('developer_mode')

    response = UserAgent.post(
      API_URL,
      payload(options, attr),
      {
        json:             true,
        jsonParseDisable: true,
        headers:          { 'X-Api-Key' => options[:api_key] },
      },
    )
    return if response.success?

    message = "Received non-OK response from Esendex API: #{error_message(response)}"
    Rails.logger.error message
    raise message
  end

  def self.definition
    {
      name:         'Esendex',
      adapter:      'sms/esendex',
      notification: [
        { name: 'options::api_key', display: __('API key'), tag: 'input', type: 'text', limit: 200, null: false },
        { name: 'options::account_reference', display: __('Account reference'), tag: 'input', type: 'text', limit: 200, null: false, placeholder: 'EXDE0000000' },
        { name: 'options::sender', display: __('Sender'), tag: 'input', type: 'text', limit: 200, null: true, placeholder: '00491710000000' },
      ]
    }
  end

  private

  def payload(options, attr)
    {
      accountReference: options[:account_reference],
      channel:          'SMS',
      from:             options[:sender].presence,
      body:             { text: attr[:message] },
      recipients:       [{ msisdn: attr[:recipient] }],
    }.compact
  end

  def error_message(response)
    body = response.body.to_s.dup.force_encoding('UTF-8')
    return response.error if !body.valid_encoding?

    parsed = JSON.parse(body)
    errors = parsed.is_a?(Hash) ? Array(parsed['errors']) : []
    errors.filter_map { |error| error['errorMessage'] if error.is_a?(Hash) }.join(', ').presence || response.error
  rescue JSON::ParserError
    response.error
  end
end
