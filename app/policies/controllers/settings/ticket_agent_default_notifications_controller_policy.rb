# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::Settings::TicketAgentDefaultNotificationsControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.ticket')
end
