# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::SelectorsControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.*')
end
