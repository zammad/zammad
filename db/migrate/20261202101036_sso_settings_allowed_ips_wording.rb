# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class SsoSettingsAllowedIpsWording < ActiveRecord::Migration[8.1]
  def change
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    update_auth_sso
    update_auth_sso_trusted_ips
  end

  private

  def update_auth_sso
    setting = Setting.find_by(name: 'auth_sso')
    return if !setting

    setting.description = 'Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction.'
    setting.preferences[:description_i18n] = ['SSO']
    setting.save!
  end

  def update_auth_sso_trusted_ips
    setting = Setting.find_by(name: 'auth_sso_trusted_ips')
    return if !setting

    setting.title       = 'Allowed SSO IP addresses'
    setting.description = 'Comma-separated list of IP addresses or CIDR ranges that may sign in via SSO.'
    setting.options[:form].first[:display] = 'Allowed SSO IP addresses'
    setting.options[:form].first[:help]    = 'IP addresses or CIDR ranges that may sign in via SSO, separated by commas. Matched against the client address Zammad determines for the request, so /auth/sso must only be reachable through the authenticating proxy.'
    setting.save!
  end
end
