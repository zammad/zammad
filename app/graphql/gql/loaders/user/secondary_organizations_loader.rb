# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Tells in one query which of the listed users have secondary organizations, so a list of users
# (e.g. the members of organizations in the customer autocompletion) does not ask once per user.
class Gql::Loaders::User::SecondaryOrganizationsLoader < GraphQL::Batch::Loader
  def perform(user_ids)
    with_secondary_organizations = ::User
      .joins(:organizations_users)
      .where(id: user_ids)
      .distinct
      .pluck(:id)
      .to_set

    user_ids.each { |user_id| fulfill(user_id, with_secondary_organizations.include?(user_id)) }
  end
end
