# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::ApplyValue::RecipientAutocomplete < FormUpdater::ApplyValue::Base

  def can_handle_field?(field:, field_attribute:)
    %w[to cc].include?(field)
  end

  def map_value(field:, config:)
    metadata = config['value']
      .split(',')
      .each_with_object({ value: [], options: [] }) do |elem, memo|
        (value, options) = user_or_email(elem.strip)

        memo[:value].push value
        memo[:options].push options
      end

    result[field].merge!(metadata)
  end

  private

  # The address stays as stored: user records hold it in lowercase, but the local part may be case-sensitive.
  def user_or_email(recipient)
    option = { value: recipient, label: recipient }

    user = find_user_by_recipient(recipient)
    option[:heading] = user.fullname if user

    [recipient, option]
  end

  # The search would also match other users whose fields contain the address.
  def find_user_by_recipient(recipient)
    return if !::User.search_preferences(context[:current_user])

    ::User.where.not(id: 1).find_by(email: recipient.downcase)
  end
end
