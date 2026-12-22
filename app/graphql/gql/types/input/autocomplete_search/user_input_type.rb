# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Input::AutocompleteSearch
  class UserInputType < InputType

    description 'Input fields for user autocomplete searches.'

    argument :except_internal_id, Integer, required: false, description: 'Optional user ID to be filtered out from results'
    argument :organization_id, GraphQL::Types::ID, required: false, description: 'Optional organization ID to find its members only, primary or secondary', loads: Gql::Types::OrganizationType
  end
end
