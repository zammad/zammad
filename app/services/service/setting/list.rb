# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Setting::List < Service::Base
  requires_current_user!

  attr_reader :area

  def initialize(area: nil)
    @area = area
  end

  def execute
    scope = area ? ::Setting.where(area:) : ::Setting.all

    scope
      .select { |setting| visible?(setting) }
      .sort_by { |setting| [setting.preferences[:prio] || 0, setting.id] }
  end

  # Also the rule of the settings subscription, so it sends no setting the list leaves out.
  def self.visible?(setting, user)
    return false if setting.preferences[:hidden] || setting.preferences[:disabled]
    return false if ::Setting.get('system_online_service') && setting.preferences[:online_service_disable]

    Pundit.policy(user, setting).show?
  end

  private

  def visible?(setting)
    self.class.visible?(setting, current_user)
  end
end
