# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

require 'delayed_job'

class ResetSettingsPlugin < Delayed::Plugin

  callbacks do |lifecycle|
    lifecycle.before(:invoke_job) do |*_args|

      Rails.logger.debug { 'Resetting Settings before Job execution' }

      # reload the settings before starting a job if one was changed,
      # otherwise it might be that changed settings
      # from other processes (e.g. Rails server)
      # are not reflected and obsolete, cached values
      # are wrongfully used
      Setting.reload_if_changed
    end
  end
end

Delayed::Worker.plugins << ResetSettingsPlugin
