# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class TextModule::Update < BaseMutation
    description 'Update a text module.'

    argument :id, GraphQL::Types::ID, description: 'The text module ID', as: :text_module, loads: Gql::Types::TextModuleType
    argument :input, Gql::Types::Input::TextModuleInputType, description: 'The text module data'

    field :text_module, Gql::Types::TextModuleType, description: 'The updated text module.'

    requires_permission 'admin.text_module'

    def resolve(text_module:, input:)
      { text_module: Service::TextModule::Update.with_current_user(context.current_user).execute(record: text_module, data: input.to_h) }
    end
  end
end
