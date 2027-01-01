# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class GroupDependentTextModules < ActiveRecord::Migration[5.1]
  def change
    rename_table :text_modules_groups, :groups_text_modules
  end
end
