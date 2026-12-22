# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6364SharingModeConditions < ActiveRecord::Migration[8.1]
  Rename = Struct.new(:old_name, :new_name, :value_mapping)

  # The flag becomes the mode, its values mapped.
  SHARED_TO_MODE = Rename.new('organization.shared', 'organization.sharing_mode', { 'true' => 'everyone', 'false' => 'none' }.freeze).freeze

  # A custom attribute of the same name was moved aside by Issue6364OrganizationSharingMode, and what refers to it
  #   follows it, before the flag takes the name. Its values are its own.
  CUSTOM_ATTRIBUTE_MOVED_ASIDE = Rename.new('organization.sharing_mode', 'organization._sharing_mode', {}.freeze).freeze

  # Where a condition keeps its value, and where a core workflow action or an attribute update of
  #   a scheduler keeps the one it sets.
  VALUE_KEYS = %w[value select set_fixed_to add_option remove_option fill_in fill_in_empty].freeze

  RECORD_ATTRIBUTES = {
    'Overview'        => %i[condition],
    'Trigger'         => %i[condition],
    'Sla'             => %i[condition],
    'Job'             => %i[condition perform],
    'Report::Profile' => %i[condition],
    'CoreWorkflow'    => %i[condition_saved condition_selected perform],
  }.freeze

  SELECTOR_SETTINGS = %w[
    ticket_auto_assignment_selector
    time_accounting_selector
    ai_assistance_ticket_summary_selector
  ].freeze

  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    @renames = [(CUSTOM_ATTRIBUTE_MOVED_ASIDE if custom_attribute_moved_aside?), SHARED_TO_MODE].compact

    migrate_records
    migrate_settings
    add_core_workflow
  end

  private

  def custom_attribute_moved_aside?
    ObjectManager::Attribute.get(object: 'Organization', name: '_sharing_mode')&.editable?
  end

  # Written without validations and callbacks: an unrelated stale record must not stop the
  #   upgrade. The caches keyed by `updated_at` still expire.
  def migrate_records
    RECORD_ATTRIBUTES.each do |model, attributes|
      model.constantize.in_batches.each_record do |record|
        changes = rewritten_attributes(record, attributes)
        next if changes.empty?

        record.update_columns(changes.merge(updated_at: Time.zone.now)) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end

  def rewritten_attributes(record, attributes)
    attributes.each_with_object({}) do |attribute, changes|
      value     = record[attribute]
      rewritten = rewrite_all(value)
      next if rewritten == value

      changes[attribute] = rewritten
    end
  end

  def migrate_settings
    SELECTOR_SETTINGS.each do |name|
      setting = Setting.get(name)
      next if setting.blank?

      rewritten = rewrite_all(setting)
      next if rewritten == setting

      Setting.set(name, rewritten)
    end
  end

  # One rename after the other, so that what the first one moves is not taken by the second.
  def rewrite_all(object)
    @renames.reduce(object) { |result, rename| rewrite(result, rename) }
  end

  def rewrite(object, rename)
    case object
    when Hash
      rewrite_hash(object, rename)
    when Array
      object.map { |entry| rewrite(entry, rename) }
    else
      object
    end
  end

  # Keyed by attribute name, or an entry of the expert form, which names its attribute in `name`.
  def rewrite_hash(hash, rename)
    return rewrite_named_entry(hash, rename) if hash.any? { |key, value| key.to_s == 'name' && old_name?(value, rename) }

    hash.each_with_object(hash.class.new) do |(key, value), result|
      if old_name?(key, rename)
        result[key.is_a?(Symbol) ? new_name(key, rename).to_sym : new_name(key, rename)] = map_values(value, rename)
      else
        result[key] = rewrite(value, rename)
      end
    end
  end

  def rewrite_named_entry(entry, rename)
    map_values(entry, rename).each_with_object(entry.class.new) do |(key, value), result|
      result[key] = key.to_s == 'name' ? new_name(value, rename) : value
    end
  end

  # Ticket workflows reach the field through the customer, as `customer.organization.shared`.
  def old_name?(name, rename)
    name = name.to_s

    name == rename.old_name || name.end_with?(".#{rename.old_name}")
  end

  def new_name(name, rename)
    "#{name.to_s.delete_suffix(rename.old_name)}#{rename.new_name}"
  end

  def map_values(entry, rename)
    return entry if !entry.is_a?(Hash)

    entry.each_with_object(entry.class.new) do |(key, value), result|
      result[key] = VALUE_KEYS.include?(key.to_s) ? map_value(value, rename) : value
    end
  end

  def map_value(value, rename)
    return value.map { |item| map_value(item, rename) } if value.is_a?(Array)
    return value if [true, false].exclude?(value) && !value.is_a?(String)

    rename.value_mapping.fetch(value.to_s, value)
  end

  def add_core_workflow
    CoreWorkflow.create_if_not_exists(
      name:            'base - admin organization sharing',
      object:          'Organization',
      condition_saved: {
        'custom.module': {
          operator: 'match all modules',
          value:    [
            'CoreWorkflow::Custom::AdminOrganizationSharing',
          ],
        },
      },
      perform:         {
        'custom.module': {
          execute: ['CoreWorkflow::Custom::AdminOrganizationSharing']
        },
      },
      changeable:      false,
      created_by_id:   1,
      updated_by_id:   1,
    )
  end
end
