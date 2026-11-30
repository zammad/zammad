# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module ApplicationHelper
  def icons_url
    Auth::RequestCache.fetch_value('icons_url') do
      "assets/images/icons.svg?#{Rails.public_path.join('assets/images/icons.svg').mtime.to_i}"
    end
  end

  # The app requests the translations of this locale without checking it against the list of locales first.
  def user_locale_meta_tag(locale)
    # A preference can hold any value, also one the database cannot look up.
    return if !locale.is_a?(String) || !locale.match?(%r{\A[\w-]+\z})
    return if !Locale.exists?(locale:, active: true)

    tag.meta(name: 'user-locale', content: locale)
  end
end
