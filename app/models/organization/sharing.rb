# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Organization::Sharing
  extend ActiveSupport::Concern

  include Organization::SharingCandidates
  include Organization::SharingGrants
  include Organization::SharingHistory
  include Organization::SharingRequests

  SHARING_MODES = %w[none per_role per_member everyone].freeze

  SHARING_SELECTIONS = {
    'per_role'   => :sharing_roles,
    'per_member' => :sharing_members,
  }.freeze

  included do
    has_and_belongs_to_many :sharing_roles,
                            class_name:   'Role',
                            join_table:   'organizations_sharing_roles',
                            before_add:   :check_sharing_role,
                            after_add:    :log_sharing_selection_added,
                            after_remove: :log_sharing_selection_removed

    has_and_belongs_to_many :sharing_members,
                            class_name:              'User',
                            join_table:              'organizations_sharing_members',
                            association_foreign_key: 'user_id',
                            before_add:              :check_sharing_member,
                            after_add:               :log_sharing_selection_added,
                            after_remove:            :log_sharing_selection_removed

    validates :sharing_mode, inclusion: { in: SHARING_MODES }

    # A save that changes neither the mode nor a selection leaves the selections alone: the save that
    #   set the mode cleared the other one.
    after_save :apply_sharing_selections, if: -> { saved_change_to_sharing_mode? || assigned_sharing_selections.any? }
  end

  # A selection is applied after the save, once the mode and the memberships of the same request
  #   are stored, whatever order they were assigned in.
  def sharing_roles=(roles)
    assign_sharing_selection(:sharing_roles, roles)
  end

  def sharing_role_ids=(ids)
    self.sharing_roles = Role.find(Array(ids).compact_blank)
  end

  def sharing_members=(users)
    assign_sharing_selection(:sharing_members, users)
  end

  def sharing_member_ids=(ids)
    self.sharing_members = User.find(Array(ids).compact_blank)
  end

  def reload(...)
    super.tap { assigned_sharing_selections.clear }
  end

  private

  def assigned_sharing_selections
    @assigned_sharing_selections ||= {}
  end

  # Changes the record itself, so that the save expires the cached association ids, as an
  #   assignment of association ids through the REST API does.
  def assign_sharing_selection(name, records)
    assigned_sharing_selections[name] = Array(records)
    self.updated_at = Time.zone.now
  end

  # A selection of another mode than the saved one is dropped, and the stored one is cleared.
  def apply_sharing_selections
    @sharing_selection_changed = false

    SHARING_SELECTIONS.each do |mode, name|
      records = sharing_mode == mode ? assigned_sharing_selections[name] : []
      next if records.nil?
      next if records.empty? && !association(name).scope.exists?

      applying_sharing_selections { association(name).writer(records) }
    end

    note_ticket_sharing_change if !previously_new_record? && (saved_change_to_sharing_mode? || sharing_selection_changed?)
  ensure
    assigned_sharing_selections.clear
  end

  # Members reconnect and load everything again with their current rights, as for a change of
  #   their own roles.
  def note_ticket_sharing_change
    User.note_membership_change_of(all_members.reorder(nil).pluck(:id))
  end

  def applying_sharing_selections
    @applying_sharing_selections = true
    yield
  ensure
    @applying_sharing_selections = false
  end

  def applying_sharing_selections?
    @applying_sharing_selections
  end

  def sharing_selection_changed?
    @sharing_selection_changed
  end

  def log_sharing_selection_added(record)
    log_sharing_selection_change('added', record)
  end

  def log_sharing_selection_removed(record)
    log_sharing_selection_change('removed', record)
  end

  # The cached association ids and the organization subscription follow a change of the record only.
  #   A selection applied after a save is not touched: the save changed the record already, and a
  #   touch would leave only `updated_at` in the saved changes that the commit callbacks read.
  def log_sharing_selection_change(type, record)
    if applying_sharing_selections?
      @sharing_selection_changed = true
    else
      touch # rubocop:disable Rails/SkipsModelValidations
      note_ticket_sharing_change
    end

    attribute, value = record.is_a?(Role) ? ['sharing_roles', record.name] : ['sharing_members', record.fullname]

    history_log(type, UserInfo.current_user_id || 1, history_attribute: attribute, id_to: record.id, value_to: value)
  end
end
