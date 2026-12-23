# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class TextModule::Add < BaseMutation
    description 'Add a new text module.'

    argument :input, Gql::Types::Input::TextModuleInputType, description: 'The text module data'

    field :text_module, Gql::Types::TextModuleType, description: 'The created text module.'

    requires_permission 'admin.text_module'

    def resolve(input:)
      { text_module: Service::TextModule::Add.with_current_user(context.current_user).execute(data: input.to_h) }
    end
  end
end
