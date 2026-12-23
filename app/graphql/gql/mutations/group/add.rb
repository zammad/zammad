# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Group::Add < BaseMutation
    description 'Add a new group.'

    argument :input, Gql::Types::Input::GroupInputType, description: 'The group data'

    field :group, Gql::Types::GroupType, description: 'The created group.'

    requires_permission 'admin.group'

    def resolve(input:)
      group_data = Gql::Types::Input::GroupInputType.merge_object_attribute_values!(input.to_h)

      { group: Service::Group::Add.with_current_user(context.current_user).execute(data: group_data) }
    end
  end
end
