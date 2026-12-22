# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Enum
  class OrganizationSharingModeType < BaseEnum
    description 'Which users of an organization can see and update the tickets of its other members'

    value 'none', 'No user.'
    value 'per_role', 'Users with one of the selected roles.'
    value 'per_member', 'The selected members.'
    value 'everyone', 'Every user of the organization.'
  end
end
