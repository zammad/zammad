# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  # Not the role type: its policy hides a role from admins of organizations who may not manage roles.
  class Organization::SharingRoleType < Gql::Types::BaseObject
    include Gql::Types::Concerns::HasInternalIdField

    description 'A role selected for ticket sharing in an organization'

    global_id_field :id

    field :name, String, null: false
  end
end
