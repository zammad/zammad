# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::UserAccessTokenControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('user_preferences.access_token')
  permit! :exists, to: 'user_preferences.password'
end
