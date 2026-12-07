# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6643ChecklistItemTextDefault < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    # Systems converted from MySQL lack the default, since MySQL TEXT columns cannot have one.
    ensure_empty_default(:checklist_items)
    ensure_empty_default(:checklist_template_items)

    Checklist::Item.reset_column_information
    ChecklistTemplate::Item.reset_column_information
  end

  private

  def ensure_empty_default(table)
    column = ActiveRecord::Base.connection.columns(table).find { |c| c.name == 'text' }
    return if !column.default.nil? || column.default_function.present?

    change_column_default table, :text, ''
  end
end
