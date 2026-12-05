# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Authorization::Provider::OpenidConnect < Authorization::Provider
  private

  def find_user
    # Deliberately case-sensitive, unlike the other login lookups, see User.by_login_case_sensitive.
    user = User.by_login_case_sensitive(uid).take

    if !user && !Setting.get('user_email_multiple_use') && info['email'].present? && !email_unverified?
      user = User.find_by(email: info['email'].downcase)
    end

    user
  end

  # A missing claim keeps the email lookup, as many identity providers do not send it.
  # Some identity providers send the claim as a string instead of a boolean.
  def email_unverified?
    auth_hash.dig('extra', 'raw_info', 'email_verified').to_s.casecmp?('false')
  end

  def user_create_login_lookup
    auth_hash['uid']
  end
end
