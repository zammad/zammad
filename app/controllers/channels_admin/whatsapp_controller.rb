# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ChannelsAdmin::WhatsappController < ChannelsAdmin::BaseController
  SENSITIVE_FIELDS = %w[access_token app_secret].freeze

  def area
    'WhatsApp::Business'.freeze
  end

  def create
    channel = Service::Channel::Whatsapp::Create
      .execute(params: params.permit!)

    render json: mask_sensitive_values(channel.as_json, channel)
  rescue => e
    raise Exceptions::UnprocessableContent, e.message
  end

  def update
    channel          = Channel.in_area(area).find(params.expect(:id))
    unmasked_params  = unmask_sensitive_params(params.permit!.to_h, channel.options)

    channel = Service::Channel::Whatsapp::Update
      .execute(params: unmasked_params, channel_id: params[:id])

    render json: mask_sensitive_values(channel.as_json, channel)
  rescue => e
    raise Exceptions::UnprocessableContent, e.message
  end

  def preload
    unmasked = unmask_preload_params

    data = Service::Channel::Whatsapp::Preload
      .execute(business_id: unmasked[:business_id], access_token: unmasked[:access_token])

    render json: { data: }
  end

  private

  def unmask_preload_params
    return params if params[:channel_id].blank?

    channel = Channel.in_area(area).find(params.expect(:channel_id))
    unmask_sensitive_params(params.permit!.to_h, channel.options)
  end

  # Masking uses dotted paths (Channel::SENSITIVE_FIELDS) for nested channel JSON responses.
  # Unmasking uses flat keys (SENSITIVE_FIELDS) for params/channel.options hashes.
  def sensitive_attributes(_input, object)
    return Channel::SENSITIVE_FIELDS if object.is_a?(Channel)

    SENSITIVE_FIELDS
  end
end
