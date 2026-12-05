# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AI::Provider::Anthropic < AI::Provider
  include AI::Provider::Concerns::HasConfigurableModel
  include AI::Provider::Concerns::HasModelsWithoutTemperatureFallback
  include AI::Provider::Concerns::ListsModels

  ANTHROPIC_API_BASE_URL = 'https://api.anthropic.com/v1'.freeze

  # The model list is paginated; its maximum page size covers the catalogue in one request.
  MODEL_LIST_PAGE_SIZE = 1000

  TRUNCATED_STOP_REASONS = {
    'max_tokens'                    => __('The response was cut off because it reached the maximum output length.'),
    'model_context_window_exceeded' => __('The response was cut off because the request and the response together exceeded the context window of the model.'),
  }.freeze

  # The API requires an output cap. Only generated tokens are billed, so this is the highest one
  # every served model accepts (the 4.5 family); thinking blocks count against it as well.
  DEFAULT_OPTIONS = {
    model:                      'claude-sonnet-4-6',
    max_tokens:                 64_000,
    temperature:                0.0,
    models_without_temperature: [
      'claude-fable-5',
      'claude-opus-4-7',
      'claude-opus-4-8',
      'claude-opus-5',
      'claude-sonnet-5',
    ],
  }.freeze

  def self.headers(config)
    {
      'Anthropic-Version' => '2023-06-01',
      'X-Api-Key'         => config[:token],
    }
  end

  def self.check_temperature_support!(config, related_object: nil)
    model            = config[:model] || DEFAULT_OPTIONS[:model]
    temperature_sent = !model_without_temperature?(model)

    request_body = {
      model:,
      max_tokens: 1,
      messages:   [{ role: 'user', content: 'Hello' }],
      stream:     false,
    }
    request_body[:temperature] = DEFAULT_OPTIONS[:temperature] if temperature_sent

    response = UserAgent.post(
      "#{ANTHROPIC_API_BASE_URL}/messages",
      request_body,
      {
        **REQUEST_TIMEOUT_OPTIONS,
        verify_ssl: true,
        headers:    headers(config),
        json:       true,
        log:        log_options(only_on_error: true, related_object:),
      },
    )

    evaluate_temperature_probe!(response, temperature_sent:)
  rescue CheckTemperatureSupportError
    raise
  rescue => e
    raise CheckTemperatureSupportError, e.message
  end

  # Anthropic's error body has no param/code fields like OpenAI's, so this matches on the
  # error type plus the message mentioning temperature instead.
  def self.temperature_unsupported?(response)
    data  = JSON.parse(response.body.to_s)
    error = data.is_a?(Hash) ? data['error'] : nil
    return false if !error.is_a?(Hash)

    error['type'] == 'invalid_request_error' && error['message'].to_s.downcase.include?('temperature')
  rescue JSON::ParserError
    false
  end

  def self.models(config, related_object: nil)
    response = model_list_response(
      "#{ANTHROPIC_API_BASE_URL}/models",
      params:         { limit: MODEL_LIST_PAGE_SIZE },
      related_object:,
      headers:        headers(config),
    )

    data = validate_response!(response)

    # Anthropic reports a display name per model, which is deliberately ignored: a model has one
    # name everywhere, and it is the id (see Concerns::ListsModels#model_descriptor).
    normalize_models(model_list_entries!(data), 'id') do |_entry, id|
      model_descriptor(id:)
    end
  end

  private

  def chat(prompt_system:, prompt_user:, prompt_image:)

    # https://platform.claude.com/docs/en/build-with-claude/vision#base64-encoded-image-example
    content = if prompt_image.is_a?(::Store)
                image = AI::PromptImage.from_store(prompt_image)

                [
                  {
                    type: 'text',
                    text: prompt_user,
                  },
                  {
                    type:   'image',
                    source: {
                      type:       'base64',
                      media_type: image.media_type,
                      data:       image.base64,
                    },
                  },
                ]
              else
                prompt_user
              end

    request_body = {
      max_tokens: options[:max_tokens],
      messages:   [
        {
          role:    'user',
          content:,
        },
      ],
      model:      model_for(prompt_image:),
      stream:     false,
      system:     prompt_system,
    }

    request_body[:temperature] = options[:temperature] if model_supports_temperature?

    response = UserAgent.post(
      "#{ANTHROPIC_API_BASE_URL}/messages",
      request_body,
      {
        **REQUEST_TIMEOUT_OPTIONS,
        verify_ssl: true,
        headers:    headers,
        json:       true,
        log:        log_options,
      },
    )

    data = validate_response!(response)
    extract_response_metadata(data)

    truncated_message = TRUNCATED_STOP_REASONS[data['stop_reason']]
    raise OutputTruncatedError, truncated_message if truncated_message

    # Models with extended thinking return one or more 'thinking' blocks before
    # the 'text' block, so the answer is not necessarily the first element.
    data['content'].find { |block| block['type'] == 'text' }&.fetch('text', nil)
  end

  def embeddings(input:)
    raise NotImplementedError, 'not implemented yet due to missing API'
  end

  def specific_metadata
    {
      model: options[:model],
    }
  end

  def headers
    self.class.headers(config)
  end

  def extract_response_metadata(data)
    @response_metadata = {
      prompt_tokens:     data.dig('usage', 'input_tokens'),
      completion_tokens: data.dig('usage', 'output_tokens'),
      total_tokens:      data.dig('usage', 'input_tokens').to_i + data.dig('usage', 'output_tokens').to_i,
    }
  end
end
