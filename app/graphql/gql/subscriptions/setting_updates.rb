# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Subscriptions
  class SettingUpdates < BaseSubscription

    # This subscription must not be broadcastable as it sends different data depending on
    #   the settings the subscriber is allowed to see (see SettingPolicy).

    description 'Updates to settings for the admin interface'

    field :setting, Gql::Types::SettingType, description: 'Updated setting'

    requires_permission 'admin.*'

    # The same settings as the list, including the ones the interface cannot edit yet.
    def update
      return no_update if !Service::Setting::List.visible?(object, context.current_user)

      { setting: object }
    end
  end
end
