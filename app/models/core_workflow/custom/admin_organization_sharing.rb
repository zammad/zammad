# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Shows admins of organizations the ticket sharing picker of the chosen mode. The pickers are no
#   object-manager attributes, so the legacy interface also receives their options from here.
class CoreWorkflow::Custom::AdminOrganizationSharing < CoreWorkflow::Custom::Backend
  PICKERS = {
    'per_role'   => 'sharing_role_ids',
    'per_member' => 'sharing_member_ids',
  }.freeze

  OPTIONS = {
    'sharing_role_ids'   => 'sharing_role_options',
    'sharing_member_ids' => 'sharing_member_options',
  }.freeze

  def saved_attribute_match?
    object?(Organization)
  end

  def selected_attribute_match?
    object?(Organization)
  end

  def perform
    PICKERS.each_value do |picker|
      result(picker == visible_picker ? 'show' : 'remove', picker)
    end

    return if !options_needed?

    result('fill_in', OPTIONS[visible_picker], picker_options, skip_rerun: true)
  end

  private

  def visible_picker
    return if !current_user.permissions?('admin.organization')

    PICKERS[params['sharing_mode'].presence || saved.sharing_mode]
  end

  # Only the legacy interface renders the options. A pick changes none of them, and a fresh list would
  #   redraw the picker the admin is searching in.
  def options_needed?
    visible_picker && !form_updater? && assets? && PICKERS.values.exclude?(last_changed_attribute)
  end

  def picker_options
    visible_picker == PICKERS['per_role'] ? role_options : member_options
  end

  def role_options
    saved.sharing_role_choices.map { |role, count| { 'value' => role.id, 'name' => role.name, 'count' => count } }
  end

  # A saved member who is no candidate any more is still offered, so that the form keeps them.
  def member_options
    members = saved.sharing_member_candidates.reorder(:firstname, :lastname, :id).to_a | saved.sharing_members.reorder(:firstname, :lastname, :id).to_a

    members.map { |member| { 'value' => member.id, 'name' => member.fullname, 'title' => member.email.presence || member.fullname } }
  end
end
