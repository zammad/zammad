# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class User::Current::OtherSession::List < BaseQuery
    include Gql::Concerns::HandlesThrottling

    description 'Fetch the other sessions of the currently logged-in user'

    type [Gql::Types::UserSessionType], null: true

    requires_permission 'user_preferences.device'

    def resolve(...)
      throttle!(limit: 10, period: 1.minute, by_identifier: context.current_user.login)

      Service::User::OtherSession::List
        .with_current_user(context.current_user)
        # sid is a SessionId object over HTTP but the public id string over the websocket channel.
        .execute(current_session_id: Rack::Session::SessionId.new(context[:sid].to_s).private_id)
    end
  end
end
