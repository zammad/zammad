# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class User::Current::AccessToken::Exists < BaseQuery

    description 'Check whether the current user has personal access tokens'

    type Boolean, null: false

    requires_permission 'user_preferences.password'

    def resolve
      Service::User::AccessToken::Exists
        .with_current_user(context.current_user)
        .execute
    end
  end
end
