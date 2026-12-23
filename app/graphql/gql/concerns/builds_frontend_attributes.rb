# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# A form field as the new frontend renders it, whatever defines the field: an object manager
#   attribute or another form definition like the one of a setting.
module Gql::Concerns::BuildsFrontendAttributes
  extend ActiveSupport::Concern

  def frontend_attribute(name:, display:, data_type:, data_option:, screens: {}, internal: true)
    data_option = data_option.to_h.with_indifferent_access

    if data_option[:relation].present? && data_option[:belongs_to].blank?
      data_option[:belongs_to] = name.to_s.humanize(capitalize: false)
    end

    {
      name:        name,
      display:     display,
      data_type:   data_type,
      data_option: data_option,
      screens:     screens,
      is_internal: internal,
    }
  end
end
