# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class SettingUpdate < BaseMutation
    description 'Update the value of a setting.'

    argument :name, String, description: 'The setting name'
    argument :value, GraphQL::Types::JSON, description: 'The new value, saved as it is sent'

    field :setting, Gql::Types::SettingType, description: 'The updated setting.'

    requires_permission 'admin.*'

    def resolve(name:, value:)
      setting = Service::Setting::Update
        .with_current_user(context.current_user)
        .execute(name:, value:)

      { setting: }
    end
  end
end
