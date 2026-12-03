# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe SsoSettingsAllowedIpsWording, type: :db_migration do
  before do
    auth_sso = Setting.find_by(name: 'auth_sso')
    auth_sso.description = 'Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction. Configure trusted proxy IP addresses or CIDR ranges from which authentication headers (%s, %s, %s) are accepted. Leave empty to accept from any IP (not recommended for production).'
    auth_sso.preferences[:description_i18n] = %w[SSO REMOTE_USER HTTP_REMOTE_USER X-Forwarded-User]
    auth_sso.save!

    trusted_ips = Setting.find_by(name: 'auth_sso_trusted_ips')
    trusted_ips.title       = 'Trusted SSO Proxy IPs'
    trusted_ips.description = 'Comma-separated list of trusted proxy IP addresses or CIDR ranges for SSO header acceptance.'
    trusted_ips.options[:form].first[:display] = 'Trusted SSO Proxy IPs'
    trusted_ips.options[:form].first.delete(:help)
    trusted_ips.save!
  end

  it 'shortens the SSO description to the switch itself', :aggregate_failures do
    migrate

    auth_sso = Setting.find_by(name: 'auth_sso')

    expect(auth_sso.description).to eq('Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction.')
    expect(auth_sso.preferences[:description_i18n]).to eq(['SSO'])
  end

  it 'describes the list as the addresses that may sign in via SSO', :aggregate_failures do
    migrate

    trusted_ips = Setting.find_by(name: 'auth_sso_trusted_ips')

    expect(trusted_ips).to have_attributes(title: 'Allowed SSO IP addresses', description: 'Comma-separated list of IP addresses or CIDR ranges that may sign in via SSO.')
    expect(trusted_ips.options[:form].first).to include(display: 'Allowed SSO IP addresses', help: start_with('IP addresses or CIDR ranges that may sign in via SSO'))
  end
end
