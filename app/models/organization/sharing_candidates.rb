# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What the ticket sharing pickers offer, and what a selection may add.
module Organization::SharingCandidates
  extend ActiveSupport::Concern

  def sharing_role_candidates
    Role.with_permissions('ticket.customer').reorder(:name)
  end

  # Number of this organization's members, primary or secondary, holding each candidate role.
  def sharing_role_member_counts
    return {} if new_record?

    sharing_role_candidates
      .joins(:users)
      .where(users: { id: all_members.reselect(:id) })
      .reorder(nil)
      .group(:id)
      .count('DISTINCT users.id')
  end

  def sharing_member_candidates
    all_members
  end

  # What the role picker offers, with the member count of each: the candidates, and selected roles
  #   that are no candidates any more, so that a form keeps them.
  def sharing_role_choices
    counts = sharing_role_member_counts

    (sharing_role_candidates.to_a | sharing_roles.reorder(:name).to_a).map { |role| [role, counts[role.id] || 0] }
  end

  private

  # Only what a save adds is checked: an entry that has gone stale since grants nothing, and must
  #   not keep the organization from being saved.
  def check_sharing_role(role)
    return if sharing_role_candidates.exists?(id: role.id)

    errors.add :base, __('Only active roles with customer permission can be selected for ticket sharing.')

    raise ActiveRecord::RecordInvalid, self
  end

  def check_sharing_member(user)
    return if sharing_member_candidates.exists?(id: user.id)

    errors.add :base, __('Only members of the organization can be selected for ticket sharing.')

    raise ActiveRecord::RecordInvalid, self
  end
end
