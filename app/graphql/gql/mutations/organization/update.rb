# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class Organization::Update < BaseMutation
    description 'Update organization data.'

    argument :id, GraphQL::Types::ID, description: 'The organization ID', as: :current_organization, loads: Gql::Types::OrganizationType
    argument :input, Gql::Types::Input::OrganizationInputType, description: 'The organization data'

    field :organization, Gql::Types::OrganizationType, description: 'The updated organization.'

    requires_permission 'admin.organization', 'ticket.agent'

    def resolve(current_organization:, input:)
      { organization: update(current_organization, input) }
    end

    private

    def update(current_organization, input)
      params = Gql::Types::Input::OrganizationInputType.merge_object_attribute_values!(input.to_h)

      set_core_workflow_information(params, ::Organization, 'edit')
      convert_sharing_selection_ids(params)

      Service::Organization::Update
        .with_current_user(context.current_user)
        .execute(organization: current_organization, organization_data: params)
    end

    # The roles and members are not loaded through their types: a role type is hidden from admins
    #   of organizations who may not manage roles.
    def convert_sharing_selection_ids(params)
      { sharing_role_ids: ::Role, sharing_member_ids: ::User }.each do |key, type|
        next if !params.key?(key)

        params[key] = internal_ids(params[key], type)
      end
    end

    def internal_ids(ids, type)
      Array(ids).map do |id|
        internal_id = GlobalID.parse(id) && Gql::ZammadSchema.internal_id_from_id(id, type:)

        internal_id || raise(ActiveRecord::RecordNotFound, "Could not find #{type} #{id}")
      end
    end
  end
end
