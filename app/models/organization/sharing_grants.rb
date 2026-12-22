# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Which customers may see the tickets of the other members of an organization.
module Organization::SharingGrants
  extend ActiveSupport::Concern

  class_methods do
    # The organizations of the user, primary or secondary, in which they may see and update the
    #   tickets of the other members. Kept for the current request only, which any commit clears
    #   (see ApplicationModel::HasRequestCache), and never on the user: a real-time connection holds
    #   one user object for its whole lifetime.
    def ticket_sharing_organization_ids(user)
      Auth::RequestCache.fetch_value("Organization/ticket_sharing_organization_ids/#{user.id}") do
        organization_ids = user.all_organization_ids
        next [].freeze if organization_ids.blank?

        where(id: organization_ids)
          .where(sharing_mode: 'everyone')
          .or(where(id: organization_ids, sharing_mode: 'per_role').where(id: granted_by_role(user, organization_ids)))
          .or(where(id: organization_ids, sharing_mode: 'per_member').where(id: granted_by_selection(user, organization_ids)))
          .pluck(:id)
          .freeze
      end
    end

    private

    # Limited to the user's organizations: otherwise PostgreSQL collects every organization that
    #   shares with the role before picking the user's, which grows with the system.
    def granted_by_role(user, organization_ids)
      customer_role_ids = Role.with_permissions('ticket.customer').joins(:users).where(users: { id: user.id }).select(:id)

      unscoped.joins(:sharing_roles).where(id: organization_ids, roles: { id: customer_role_ids }).select(:id)
    end

    def granted_by_selection(user, organization_ids)
      unscoped.joins(:sharing_members).where(id: organization_ids, users: { id: user.id }).select(:id)
    end
  end
end
