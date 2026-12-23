# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class TextModule::List < BaseList
    description 'Fetch all text modules for the admin interface'

    requires_permission 'admin.text_module'

    lists Service::TextModule::List

    type Gql::Types::TextModuleType.connection_type, null: false
  end
end
