# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Group::Update < BaseMutation
    description 'Update a group.'

    argument :id, GraphQL::Types::ID, description: 'The group ID', as: :group, loads: Gql::Types::GroupType
    argument :input, Gql::Types::Input::GroupInputType, description: 'The group data'

    field :group, Gql::Types::GroupType, description: 'The updated group.'

    requires_permission 'admin.group'

    def resolve(group:, input:)
      group_data = Gql::Types::Input::GroupInputType.merge_object_attribute_values!(input.to_h)

      { group: Service::Group::Update.with_current_user(context.current_user).execute(record: group, data: group_data) }
    end
  end
end
