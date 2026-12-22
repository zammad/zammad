# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  class OrganizationType < Gql::Types::BaseObject
    include Gql::Types::Concerns::HasDefaultModelFields
    include Gql::Types::Concerns::HasScopedModelUserRelations
    include Gql::Types::Concerns::HasInternalIdField
    include Gql::Types::Concerns::HasInternalNoteField
    include Gql::Types::Concerns::HasPunditAuthorization

    description 'Organizations that users can belong to'

    implements Gql::Types::ObjectAttributeValuesInterface

    scoped_fields do
      field :name, String
      field :active, Boolean
      field :vip, Boolean
      field :domain, String
      field :domain_assignment, Boolean
      field :members, Gql::Types::UserType.connection_type, description: 'Users assigned via primary organization'
      field :secondary_members, Gql::Types::UserType.connection_type, description: 'Users assigned via secondary organization'
      field :all_members, Gql::Types::UserType.connection_type, description: 'All assigned users'
      field :tickets_count, Gql::Types::TicketCountType, method: :itself
    end

    field :sharing_mode, Gql::Types::Enum::OrganizationSharingModeType, description: 'Which users can see the tickets of the other members, for admins of organizations only'
    field :sharing_roles, Gql::Types::Organization::SharingRoleType.connection_type, description: 'Roles selected for ticket sharing, for admins of organizations only'
    field :sharing_members, Gql::Types::UserType.connection_type, description: 'Members selected for ticket sharing, for admins of organizations only'

    field :policy, Gql::Types::Policy::DefaultType, null: false, method: :itself

    def sharing_mode
      object.sharing_mode if sharing_visible?
    end

    def sharing_roles
      object.sharing_roles.reorder(:name) if sharing_visible?
    end

    def sharing_members
      object.sharing_members.reorder(:firstname, :lastname, :id) if sharing_visible?
    end

    private

    def sharing_visible?
      context.current_user.permissions?('admin.organization')
    end
  end
end
