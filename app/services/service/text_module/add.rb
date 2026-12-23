# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::TextModule::Add < Service::Base
  include Service::Concerns::CreatesRecord

  creates ::TextModule
end
