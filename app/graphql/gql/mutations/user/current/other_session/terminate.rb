# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class User::Current::OtherSession::Terminate < BaseMutation
    include Gql::Concerns::HandlesThrottling

    description 'Log out the other sessions of the currently logged-in user.'

    field :success, Boolean, description: 'This indicates if the other sessions were terminated successfully.'

    requires_permission 'user_preferences.password'

    def throttle_if_needed!(...)
      throttle!(limit: 10, period: 1.minute, by_identifier: context.current_user.login)
    end

    def resolve
      Service::User::OtherSession::Terminate
        .with_current_user(context.current_user)
        # sid is a SessionId object over HTTP but the public id string over the websocket channel.
        .execute(current_session_id: Rack::Session::SessionId.new(context[:sid].to_s).private_id)

      { success: true }
    end
  end
end
