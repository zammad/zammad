# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Service::Group::Add < Service::Base
  include Service::Concerns::CreatesRecord
  include Service::Concerns::HandlesCoreWorkflow

  creates ::Group

  private

  def prepare(data)
    set_core_workflow_information(data, ::Group)

    data
  end
end
