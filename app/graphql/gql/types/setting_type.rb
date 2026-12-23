# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  class SettingType < Gql::Types::BaseObject
    include Gql::Types::Concerns::IsModelObject
    include Gql::Types::Concerns::HasPunditAuthorization
    include Setting::SensitiveAttributes

    description 'Settings as configured by administrators'

    field :name, String, null: false
    field :title, String, null: false
    field :description, String
    field :area, String, null: false
    field :attributes, [Gql::Types::ObjectManager::FrontendAttributeType, { null: false }], description: 'The form fields that edit the value'
    field :value, GraphQL::Types::JSON, description: 'The current value, sensitive parts are masked'
    field :preferences, GraphQL::Types::JSON

    def attributes
      frontend_attributes.attributes
    end

    def value
      payload = @object.as_json

      SensitiveParamsHelper
        .new(sensitive_attributes(payload, @object))
        .mask(payload)
        .dig('state_current', 'value')
    end

    private

    def frontend_attributes
      @frontend_attributes ||= Gql::FrontendAttributes::SettingForm.new(@object)
    end
  end
end
