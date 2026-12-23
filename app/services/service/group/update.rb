# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Group::Update < Service::Base
  include Service::Concerns::UpdatesRecord
  include Service::Concerns::HandlesCoreWorkflow

  private

  def prepare(data)
    set_core_workflow_information(data, ::Group, 'edit')

    data
  end
end
