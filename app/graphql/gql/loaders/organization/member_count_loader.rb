# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Counts the members of the listed organizations in one query, the same ones as
#   Organization#all_members, so a list of organizations does not count them one by one.
class Gql::Loaders::Organization::MemberCountLoader < GraphQL::Batch::Loader
  def perform(organization_ids)
    counts = ActiveRecord::Base.connection.select_rows(count_sql(organization_ids)).to_h

    organization_ids.each { |organization_id| fulfill(organization_id, counts[organization_id] || 0) }
  end

  private

  def count_sql(organization_ids)
    ActiveRecord::Base.sanitize_sql_array([<<~SQL.squish, organization_ids, organization_ids])
      SELECT organization_id, COUNT(*) FROM (
        SELECT organization_id, id AS user_id FROM users WHERE organization_id IN (?)
        UNION
        SELECT organization_id, user_id FROM organizations_users WHERE organization_id IN (?)
      ) members
      GROUP BY organization_id
    SQL
  end
end
