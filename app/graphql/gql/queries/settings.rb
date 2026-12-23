# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class Settings < BaseQuery
    description 'Fetch the settings of the admin interface, all of them or the ones of one area'

    argument :area, String, required: false, description: 'Only the settings of this area, e.g. System::Branding'

    type [Gql::Types::SettingType, { null: false }], null: false

    requires_permission 'admin.*'

    def resolve(area: nil)
      # A setting without a form the interface can render comes without attributes, its page points to the old UI.
      Service::Setting::List
        .with_current_user(context.current_user)
        .execute(area:)
    end
  end
end
