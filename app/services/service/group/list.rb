# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Group::List < Service::Base
  include Service::Concerns::ListsRecords

  lists ::Group, search_columns: %w[name note], sort_columns: %w[name]
end
