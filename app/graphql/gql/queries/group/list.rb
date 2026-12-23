# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class Group::List < BaseList
    description 'Fetch all groups for the admin interface'

    requires_permission 'admin.group'

    lists Service::Group::List

    type Gql::Types::GroupType.connection_type, null: false
  end
end
