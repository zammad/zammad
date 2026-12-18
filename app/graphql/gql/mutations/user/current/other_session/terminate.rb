# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  class User::Current::OtherSession::Terminate < BaseMutation

    description 'Log out the other sessions of the currently logged-in user.'

    field :success, Boolean, description: 'This indicates if the other sessions were terminated successfully.'

    requires_permission 'user_preferences.password'

    def resolve
      Service::User::OtherSession::Terminate
        .with_current_user(context.current_user)
        # sid is a SessionId object over HTTP but the public id string over the websocket channel.
        .execute(current_session_id: Rack::Session::SessionId.new(context[:sid].to_s).private_id)

      { success: true }
    end
  end
end
