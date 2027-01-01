# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::PackagesControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.package')
end
