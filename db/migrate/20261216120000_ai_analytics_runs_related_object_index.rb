# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AIAnalyticsRunsRelatedObjectIndex < ActiveRecord::Migration[8.1]
  # Installations set up from the base migrations never got the index that `t.references` adds implicitly.
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    add_index :ai_analytics_runs, %i[related_object_type related_object_id], name: 'index_ai_analytics_runs_on_related_object', if_not_exists: true
  end
end
