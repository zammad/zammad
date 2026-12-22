# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What the history of an organization shows of its ticket sharing.
module Organization::SharingHistory
  extend ActiveSupport::Concern

  # The ticket sharing is shown to admins of organizations only, its history too.
  def history_attributes_hidden_for(user)
    return [] if user&.permissions?('admin.organization')

    Organization::SHARING_ATTRIBUTES
  end

  # The history names a mode by its label in the forms, as it names a relation.
  def history_attribute_changes(key, value_changes)
    return super if key.to_s != 'sharing_mode'

    labels = ObjectManager::Attribute.get(object: 'Organization', name: 'sharing_mode')&.data_option&.dig(:historical_options) || {}

    super(key, value_changes.map { |mode| labels[mode] || mode })
  end
end
