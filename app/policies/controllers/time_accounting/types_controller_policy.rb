# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::TimeAccounting::TypesControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.time_accounting')
end
