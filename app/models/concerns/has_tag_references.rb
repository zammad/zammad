# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# For a model that keeps tag names in an attribute Tag::Item does not find by its column name.
module HasTagReferences
  extend ActiveSupport::Concern

  included do
    class_attribute :tag_reference_attributes, instance_writer: false, default: [].freeze
  end

  # Returns whether a name was replaced. Tag::Item saves the object.
  def update_tag_references(old_name, new_name)
    tag_reference_attributes
      .map { |attribute| Tag::Item.update_tag_values(self[attribute], old_name, new_name) }
      .any?
  end
end
