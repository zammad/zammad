# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class OrganizationsUsersUniqueIndex < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    remove_duplicate_pairs

    add_index :organizations_users, %i[user_id organization_id], unique: true

    # Covered by the leading column of the unique index above. Systems moved
    # from MySQL carry it under a pgloader name.
    connection.indexes(:organizations_users)
      .select { it.columns == %w[user_id] }
      .each { remove_index :organizations_users, name: it.name }
  end

  private

  # The table has no primary key, so the rows of a pair differ in ctid only.
  def remove_duplicate_pairs
    execute(<<~SQL.squish)
      DELETE FROM organizations_users a
      USING organizations_users b
      WHERE a.user_id = b.user_id
        AND a.organization_id = b.organization_id
        AND a.ctid > b.ctid
    SQL
  end
end
