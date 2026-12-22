# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Updater::Organization::Edit < FormUpdater::Updater
  include FormUpdater::Concerns::ChecksCoreWorkflow

  core_workflow_screen 'edit'

  def self.required_permissions
    %w[ticket.agent admin.organization]
  end

  def self.object_pundit_method
    :update?
  end

  def object_type
    ::Organization
  end

  # The ticket sharing pickers are no object-manager attributes, so their data comes from here,
  #   for admins of organizations only. Core Workflow shows the picker of the mode.
  def resolve
    if meta[:initial] && object && current_user.permissions?('admin.organization')
      result['sharing_role_ids']   = sharing_role_ids
      result['sharing_member_ids'] = sharing_member_ids
    end

    super
  end

  private

  def sharing_role_ids
    {
      initialValue: object.sharing_role_ids,
      options:      object.sharing_role_choices.map { |role, count| { value: role.id, label: role.name, memberCount: count } },
    }
  end

  # The selected members only: a selection can run into the hundreds, the others come from the member search.
  #   As GraphQL's selected members, for an admin of organizations who may list no users otherwise. The
  #   selection list of the desktop view reads the user under `user`, as the user search delivers it.
  def sharing_member_ids
    members = object.sharing_members.includes(:organization, :organizations).reorder(:firstname, :lastname, :id)

    {
      initialValue: members.map(&:id),
      options:      members.map { |member| member_option(member) },
    }
  end

  def member_option(member)
    option = FormUpdater::ApplyValue::UserAutocomplete.option(member, current_user:)

    option.except(:object).merge(user: option[:object])
  end
end
