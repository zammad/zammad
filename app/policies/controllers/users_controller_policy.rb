# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Controllers::UsersControllerPolicy < Controllers::ApplicationControllerPolicy
  permit! %i[import_example import_start unlock], to: 'admin.user'
  permit! %i[search history create update], to: ['ticket.agent', 'admin.user']
  permit! :other_sessions, to: 'user_preferences.device'
  permit! :other_sessions_terminate, to: 'user_preferences.password'
end
