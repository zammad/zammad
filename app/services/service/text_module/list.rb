# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::TextModule::List < Service::Base
  include Service::Concerns::ListsRecords

  lists ::TextModule, search_columns: %w[name keywords content], sort_columns: %w[name keywords content], preload: %i[groups]
end
