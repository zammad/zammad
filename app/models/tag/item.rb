# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Tag::Item < ApplicationModel
  validates :name,
            presence:   true,
            format:     { without: %r{,|\*}, message: __('Commas and stars are not allowed in name.') },
            uniqueness: { case_sensitive: true }

  before_save :fill_namedowncase

  has_many :tags, foreign_key: 'tag_item_id',
                  inverse_of:  :tag_item,
                  dependent:   :destroy

  scope :recommended, lambda {
    left_outer_joins(:tags)
      .group(:id)
      .reorder('COUNT(tags.tag_item_id) DESC, name ASC')

  }

  scope :filter_by_name, lambda { |query|
    where('name_downcase LIKE ?', "%#{SqlHelper.quote_like(query.strip.downcase)}%")
      .reorder(name: :asc)
  }

  scope :filter_or_recommended, lambda { |query|
    query.blank? ? recommended : filter_by_name(query)
  }

=begin

lookup by name and create tag item

tag_item = Tag::Item.lookup_by_name_and_create('some tag')

=end

  def self.lookup_by_name_and_create(name)
    name = name.strip

    tag_item = Tag::Item.lookup(name: name)
    return tag_item if tag_item

    create_or_find_by_name!(name)
  end

  # Another transaction may create the same name after the lookup. The validation
  # rejects it once that transaction has committed, the unique index before.
  # Not create_or_find_by!: it re-reads FOR UPDATE, which blocks tagging with this item until the caller commits.
  def self.create_or_find_by_name!(name)
    transaction(requires_new: true) { create!(name:) }
  rescue ActiveRecord::RecordNotUnique
    find_by!(name:)
  rescue ActiveRecord::RecordInvalid => e
    raise if !e.record.errors.of_kind?(:name, :taken)

    find_by!(name:)
  end
  private_class_method :create_or_find_by_name!

=begin

rename tag items

Tag::Item.rename(
  id: existing_tag_item_to_rename,
  name: 'new tag item name',
  updated_by_id: current_user.id,
)

=end

  def self.rename(data)

    new_tag_name         = data[:name].strip
    old_tag_item         = Tag::Item.find(data[:id])
    already_existing_tag = Tag::Item.lookup(name: new_tag_name)

    # check if no rename is needed
    return true if new_tag_name == old_tag_item.name

    tags = transaction do
      if already_existing_tag
        merge_into_existing(old_tag_item, already_existing_tag)
      else
        rename_item(old_tag_item, new_tag_name)
      end
    end

    # Not inside the transaction: every touched object would stay locked until the commit.
    touch_tagged_objects(tags)

    true
  end

  def self.merge_into_existing(old_tag_item, already_existing_tag)
    tags = Tag.where(tag_item_id: old_tag_item.id).to_a

    # re-assign old tag to already existing tag
    tags.each do |tag|

      # check if tag already exists on object
      if Tag.exists?(tag_object_id: tag.tag_object_id, o_id: tag.o_id, tag_item_id: already_existing_tag.id)
        tag.destroy
        next
      end

      # re-assign
      tag.tag_item_id = already_existing_tag.id
      tag.save
    end

    update_referenced_objects(old_tag_item.name, already_existing_tag.name)

    # delete not longer used tag
    old_tag_item.destroy

    tags
  end
  private_class_method :merge_into_existing

  def self.rename_item(old_tag_item, new_tag_name)
    old_tag_name = old_tag_item.name

    # update new tag name
    old_tag_item.name = new_tag_name
    old_tag_item.save!

    # The name as stored: a name longer than the column is cut on save.
    update_referenced_objects(old_tag_name, old_tag_item.name)

    Tag.where(tag_item_id: old_tag_item.id).to_a
  end
  private_class_method :rename_item

  def self.touch_tagged_objects(tags)
    tags.each do |tag|
      Tag.touch_reference_by_params(
        object: Tag::Object.lookup(id: tag.tag_object_id).name,
        o_id:   tag.o_id,
      )
    end
  end
  private_class_method :touch_tagged_objects

=begin

remove tag item (destroy with reverences)

Tag::Item.remove(id)

=end

  def self.remove(id)

    # search for references, destroy and touch
    Tag.where(tag_item_id: id).each do |tag|
      tag_object = Tag::Object.lookup(id: tag.tag_object_id)
      tag.destroy
      Tag.touch_reference_by_params(
        object: tag_object.name,
        o_id:   tag.o_id,
      )
    end
    Tag::Item.find(id).destroy
    true
  end

  def fill_namedowncase
    self.name_downcase = name.downcase
    true
  end

=begin

Update the tag names in the condition and perform attributes of every model that has one,
such as overviews, triggers, schedulers, macros, SLAs, report profiles, postmaster filters and core workflows,
in the models that include HasTagReferences, such as ticket templates and AI agents,
and in the settings that hold a ticket condition.

=end

  REFERENCING_ATTRIBUTES = %w[condition perform condition_saved condition_selected].freeze

  REFERENCING_SETTINGS = %w[
    ticket_auto_assignment_selector
    time_accounting_selector
    ai_assistance_ticket_summary_selector
  ].freeze

  # Postmaster filters name the tags by mail header, everything else by ticket attribute.
  MAIL_HEADER_KEYS = %w[x-zammad-ticket-tags x-zammad-ticket-followup-tags].freeze
  REFERENCING_KEYS = ['ticket.tags', *MAIL_HEADER_KEYS].freeze

  def self.update_referenced_objects(old_name, new_name)
    all_objects.each do |object|
      changed = false

      referencing_attributes(object.class).each do |attribute|
        changed |= update_tag_values(object[attribute], old_name, new_name)
      end

      changed |= object.update_tag_references(old_name, new_name) if object.is_a?(HasTagReferences)

      save_referencing_object(object) if changed
    end

    update_referenced_settings(old_name, new_name)
  end

  def self.save_referencing_object(object)
    object.save!
  rescue ActiveRecord::RecordInvalid, Exceptions::InvalidAttribute => e
    raise Exceptions::UnprocessableContent
      .new __('The tag could not be renamed because an object that uses it could not be saved: %s'),
           ["#{object.class.name} / #{object.name} (##{object.id}): #{e.message}"]
  end
  private_class_method :save_referencing_object

  def self.all_objects
    Models.all.keys
      .select { |model| model.include?(HasTagReferences) || referencing_attributes(model).present? }
      .flat_map(&:all)
  end

  def self.referencing_attributes(model)
    model.column_names & REFERENCING_ATTRIBUTES
  end

  # Reads the records: the cache behind Setting.get may not have a change of another process yet.
  def self.update_referenced_settings(old_name, new_name)
    Setting.where(name: REFERENCING_SETTINGS).each do |setting|
      value = setting.state_current[:value]
      next if !value.is_a?(Hash)
      next if !update_tag_values(value[:condition], old_name, new_name)

      setting.save!
    end
  end

  def self.update_tag_values(data, old_name, new_name)
    return false if !data.is_a?(Hash)

    return update_conditions_array(data[:conditions], old_name, new_name) if data.key?(:conditions)

    update_condition_hash(data, old_name, new_name)
  end

  def self.update_conditions_array(conditions, old_name, new_name)
    changed = false

    conditions.each do |condition|
      if condition.key?(:conditions)
        # Nested condition group
        changed |= update_conditions_array(condition[:conditions], old_name, new_name)
      else
        next if !tag_condition?(condition[:name])
        next if !tag_includes?(condition[:value], old_name)

        condition[:value] = update_name(condition[:value], old_name, new_name)
        changed = true
      end
    end

    changed
  end

  def self.update_condition_hash(hash, old_name, new_name)
    changed = false

    hash.each do |key, condition|
      next if !tag_condition?(key)
      next if !condition.is_a?(Hash)
      next if !tag_includes?(condition[:value], old_name)

      condition[:value] = update_name(condition[:value], old_name, new_name)
      changed = true
    end

    changed
  end

  def self.update_name(value, old_name, new_name)
    names = tag_names(value).map { |name| name == old_name ? new_name : name }.uniq

    value.is_a?(Array) ? names : names.join(', ')
  end

  def self.tag_condition?(key)
    REFERENCING_KEYS.include?(key.to_s.downcase)
  end

  def self.tag_includes?(value, tag)
    tag_names(value).include?(tag)
  end

  # Any spacing around the commas: the code that evaluates these values strips each name.
  def self.tag_names(value)
    return value if value.is_a?(Array)

    value.to_s.split(',').map(&:strip).compact_blank
  end
  private_class_method :tag_names
end
