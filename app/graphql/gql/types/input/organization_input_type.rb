# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Input
  class OrganizationInputType < Gql::Types::BaseInputObject
    include Gql::Types::Input::Concerns::ProvidesObjectAttributeValues

    description 'The organization insert/update fields.'

    argument :name, String, required: false, description: 'The organization name'
    argument :sharing_mode, Gql::Types::Enum::OrganizationSharingModeType, required: false, description: 'Which users can see the tickets of the other members, for admins of organizations only'
    argument :sharing_role_ids, [GraphQL::Types::ID], required: false, description: 'The roles selected for ticket sharing, for admins of organizations only'
    argument :sharing_member_ids, [GraphQL::Types::ID], required: false, description: 'The members selected for ticket sharing, for admins of organizations only'
    argument :domain, String, required: false, description: 'The organization domain'
    argument :domain_assignment, Boolean, required: false, description: 'The organization domain assignment flag'
    argument :vip, Boolean, required: false, description: 'The organization VIP flag'
    argument :active, Boolean, required: false, description: 'The organization active flag'
    argument :note, String, required: false, description: 'The organization note'

    def self.object_attribute_values_object
      'Organization'
    end
  end
end
