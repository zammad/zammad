# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class TriggerWebhookJob::RecordPayload::Base

  USER_ATTRIBUTE_FILTER = %w[
    last_login
    login_failed
    password
    preferences
    group_ids
    groups
    authorization_ids
    authorizations
  ].freeze

  # The selected roles and members stay out; the mode and the derived flag are handed to the receiver.
  ORGANIZATION_ATTRIBUTE_FILTER = %w[
    sharing_role_ids
    sharing_roles
    sharing_member_ids
    sharing_members
  ].freeze

  attr_reader :record

  def initialize(record)
    @record = record
  end

  def generate
    reflect_on_associations.each_with_object(record_attributes) do |association, result|
      result[association.name.to_s] = resolved_association(association)
    end
  end

  def resolved_association(association)
    id = record_attributes["#{association.name}_id"]
    return {} if id.blank?

    associated_record = association.klass.lookup(id: id)
    associated_record_attributes(associated_record)
  end

  def record_attributes
    @record_attributes ||= attributes_with_association_names(record)
  end

  def reflect_on_associations
    record.class.reflect_on_all_associations.select do |association|
      self.class.const_get(:ASSOCIATIONS).include?(association.name)
    end
  end

  def associated_record_attributes(record)
    return {} if record.blank?

    attributes = attributes_with_association_names(record)
    return organization_attributes(record, attributes) if record.instance_of?(::Organization)
    return attributes if !record.instance_of?(::User)

    attributes.except(*USER_ATTRIBUTE_FILTER)
  end

  # Set here, as the attributes of a context without a user leave out the ticket sharing altogether.
  def organization_attributes(record, attributes)
    attributes
      .except(*ORGANIZATION_ATTRIBUTE_FILTER)
      .merge('shared' => record.shared?, 'sharing_mode' => record.sharing_mode)
      .sort.to_h
  end

  def attributes_with_association_names(record)
    record.attributes_with_association_names.sort.to_h
  end
end
