# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Converts the form definition of a setting (`options[:form]`) into frontend attributes, the field
#   description the new frontend renders for object manager attributes as well.
class Gql::FrontendAttributes::SettingForm
  include Gql::Concerns::BuildsFrontendAttributes

  # The form definition predates the object manager and names two options differently.
  RENAMED_OPTIONS = { 'input_type' => 'type', 'help' => 'note' }.freeze

  attr_reader :setting

  def initialize(setting)
    @setting = setting
  end

  # Nil when the setting needs an editor the new frontend does not know yet: a custom editor of the
  #   legacy page, or a field type outside the object manager vocabulary the frontend renders.
  def attributes
    return editor.attributes if editor
    return if setting.preferences[:controller].present?

    result = form_fields.map { |field| attribute(field) }
    return if result.blank? || result.any? { |item| ::ObjectManager::Attribute::DATA_TYPES.exclude?(item[:data_type]) }

    result
  end

  private

  def editor
    return if setting.preferences[:controller].blank?

    @editor ||= "#{self.class}::#{setting.preferences[:controller]}".safe_constantize&.new(setting)
  end

  def form_fields
    Array(setting.options[:form]).map { |field| field.to_h.with_indifferent_access }
  end

  def attribute(field)
    frontend_attribute(
      name:        field[:name],
      display:     field[:display].presence || setting.title,
      data_type:   field[:tag],
      data_option: field.except(:name, :display, :tag).transform_keys { |key| RENAMED_OPTIONS.fetch(key, key) },
    )
  end
end
