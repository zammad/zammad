# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class TextModule::Delete < BaseMutation
    description 'Delete a text module.'

    argument :id, GraphQL::Types::ID, description: 'The text module ID', as: :text_module, loads: Gql::Types::TextModuleType

    field :success, Boolean, description: 'Whether the text module was deleted.'

    requires_permission 'admin.text_module'

    def resolve(text_module:)
      Service::TextModule::Delete.with_current_user(context.current_user).execute(record: text_module)

      { success: true }
    end
  end
end
