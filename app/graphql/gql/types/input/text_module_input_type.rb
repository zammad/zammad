# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Input
  class TextModuleInputType < Gql::Types::BaseInputObject
    description 'The text module add/update fields.'

    argument :name, String, required: false, description: 'The text module name'
    argument :keywords, String, required: false, description: 'Keywords to find the text module'
    argument :content, String, required: false, description: 'The text module content'
    argument :group_ids, [GraphQL::Types::ID], required: false, description: 'Groups the text module is limited to'
    argument :active, Boolean, required: false, description: 'The text module active flag'
    argument :note, String, required: false, description: 'The text module note'

    transform :transform_group_ids

    def transform_group_ids(payload)
      payload.to_h.tap do |result|
        next if !result.key?(:group_ids)

        ids       = Array(result[:group_ids])
        group_ids = Gql::ZammadSchema.internal_ids_from_ids(ids, type: ::Group)

        # Dropping the IDs of other types would widen the text module to all groups.
        raise GraphQL::ExecutionError, __('The text module can only be limited to groups.') if group_ids.size != ids.size

        result[:group_ids] = group_ids
      end
    end
  end
end
