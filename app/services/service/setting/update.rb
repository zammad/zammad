# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Setting::Update < Service::Base
  include ::Setting::SensitiveAttributes

  requires_current_user!

  attr_reader :name, :value

  def initialize(name:, value:)
    @name  = name
    @value = value
  end

  def execute
    setting = ::Setting.find_by!(name:)

    Pundit.authorize(current_user, setting, :update?)
    raise Exceptions::Forbidden, __('This setting cannot be changed in this system.') if online_service_protected?(setting)

    UserInfo.with_user_id(current_user.id) do
      ::Setting.set(name, unmasked_value(setting))
    end

    setting.reload
  end

  private

  def online_service_protected?(setting)
    ::Setting.get('system_online_service') && setting.preferences[:online_service_disable]
  end

  def unmasked_value(setting)
    payload = { 'state_current' => { 'value' => value } }

    SensitiveParamsHelper
      .new(sensitive_attributes(payload, setting))
      .unmask(payload, setting)
      .dig('state_current', 'value')
  end
end
