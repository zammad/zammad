# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AddSsoLoginSourceSetting, type: :db_migration do
  before do
    Setting.find_by(name: 'auth_sso_login_source').destroy!

    auth_sso = Setting.find_by(name: 'auth_sso')
    auth_sso.description       = 'Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction.'
    auth_sso.preferences[:sub] = ['auth_sso_trusted_ips']
    auth_sso.save!
  end

  it 'adds the login source setting with the current behaviour as its value', :aggregate_failures do
    migrate

    setting = Setting.find_by(name: 'auth_sso_login_source')

    expect(setting).to have_attributes(area: 'Security::ThirdPartyAuthentication::SSO', frontend: false)
    expect(Setting.get('auth_sso_login_source')).to eq('any')
    expect(setting.preferences).to include(validations: ['Setting::Validation::SsoLoginSource'], online_service_disable: true)
  end

  it 'shows the login source below the allowed IP addresses in the SSO setting and describes both', :aggregate_failures do
    migrate

    auth_sso = Setting.find_by(name: 'auth_sso')

    expect(auth_sso.preferences[:sub]).to eq(%w[auth_sso_trusted_ips auth_sso_login_source])
    expect(auth_sso.description).to eq('Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction. The allowed IP addresses are matched against the client address of each SSO request. The login source defines where Zammad reads the user login from; all other sources are ignored.')
  end
end
