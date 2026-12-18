# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::User::AccessToken::Exists < Service::Base
  requires_current_user!

  def execute
    Service::User::AccessToken::List
      .with_current_user(current_user)
      .execute
      .exists?
  end
end
