# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class BaseList < BaseQuery
    description 'Base class for the paginated, searchable and sortable lists of the admin interface'

    argument :search, String, required: false, description: 'Only return records matching this term'
    argument :order_by, String, required: false, description: 'Attribute to sort by, defaults to the name'
    argument :order_direction, Gql::Types::Enum::OrderDirectionType, required: false, description: 'Sort direction'

    class_attribute :list_service

    def self.lists(service)
      self.list_service = service
    end

    def resolve(search: nil, order_by: nil, order_direction: nil)
      list_service
        .with_current_user(context.current_user)
        .execute(search:, order_by:, order_direction:)
    end
  end
end
