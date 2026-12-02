# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AI::Provider::OpenAI < AI::Provider
  include AI::Provider::Concerns::HandlesOpenAIMessages
  include AI::Provider::Concerns::HasConfigurableModel
  include AI::Provider::Concerns::HasModelsWithoutTemperatureFallback
  include AI::Provider::Concerns::ListsModels

  OPENAI_API_BASE_URL = 'https://api.openai.com/v1'.freeze

  DEFAULT_OPTIONS = {
    temperature:                0.1,
    model:                      'gpt-4.1',
    models_without_temperature: [%r{\Agpt-[5-9]}, %r{\Ao\d}]
  }.freeze

  RECOMMENDED_EMBEDDING_MODEL = 'text-embedding-3-small'.freeze

  # OpenAI tells some failures apart only in the error body, not in the status.
  ERROR_CODES_BY_TYPE = {
    'insufficient_quota' => 402, # sent with 429, the status of a rate limit
  }.freeze

  def self.supports_embeddings?
    true
  end

  def self.recommended_embedding_model
    RECOMMENDED_EMBEDDING_MODEL
  end

  def self.error_code_for(response)
    ERROR_CODES_BY_TYPE[response_error(response)&.dig('type')] || super
  end

  def self.check_temperature_support!(config, related_object: nil)
    model            = config[:model] || DEFAULT_OPTIONS[:model]
    temperature_sent = !model_without_temperature?(model)

    request_body = {
      model:,
      messages: [{ role: 'user', content: 'Hello' }],
      stream:   false,
      store:    false,
    }
    request_body[:temperature] = DEFAULT_OPTIONS[:temperature] if temperature_sent

    response = UserAgent.post(
      "#{OPENAI_API_BASE_URL}/chat/completions",
      request_body,
      {
        **REQUEST_TIMEOUT_OPTIONS,
        verify_ssl:   true,
        bearer_token: config[:token],
        json:         true,
        log:          log_options(only_on_error: true, related_object:),
      },
    )

    evaluate_temperature_probe!(response, temperature_sent:)
  rescue CheckTemperatureSupportError
    raise
  rescue => e
    raise CheckTemperatureSupportError, e.message
  end

  def self.models(config, related_object: nil)
    response = model_list_response("#{OPENAI_API_BASE_URL}/models", related_object:, bearer_token: config[:token])

    data = validate_response!(response)

    # OpenAI reports nothing but the ids, so the capabilities come from the heuristics.
    normalize_models(model_list_entries!(data), 'id') do |_entry, id|
      model_descriptor(id:)
    end
  end

  private

  def chat(prompt_system:, prompt_user:, prompt_image:)
    request_body = {
      model:           model_for(prompt_image:),
      messages:        messages_for(prompt_system:, prompt_user:, prompt_image:),
      response_format: {
        type: options[:json_response] ? 'json_object' : 'text'
      },
      stream:          false,
      store:           false,
    }

    # Only include temperature if the model supports it
    request_body[:temperature] = options[:temperature] if model_supports_temperature?

    response = UserAgent.post(
      "#{OPENAI_API_BASE_URL}/chat/completions",
      request_body,
      {
        **REQUEST_TIMEOUT_OPTIONS,
        verify_ssl:   true,
        bearer_token: config[:token],
        json:         true,
        log:          log_options,
      },
    )

    data = validate_response!(response)
    extract_response_metadata(data)

    data['choices'].first['message']['content']
  end

  def embeddings(input:)
    response = UserAgent.post(
      "#{OPENAI_API_BASE_URL}/embeddings",
      {
        model: embedding_model!,
        input: input,
      },
      {
        **REQUEST_TIMEOUT_OPTIONS,
        verify_ssl:   true,
        bearer_token: config[:token],
        json:         true,
        log:          log_options,
      },
    )

    data = validate_response!(response)
    data['data'].pluck('embedding')
  end

  def specific_metadata
    {
      model: options[:model],
    }
  end

  def extract_response_metadata(data)
    @response_metadata = {
      prompt_tokens:     data.dig('usage', 'prompt_tokens'),
      completion_tokens: data.dig('usage', 'completion_tokens'),
      total_tokens:      data.dig('usage', 'total_tokens'),
    }
  end
end
