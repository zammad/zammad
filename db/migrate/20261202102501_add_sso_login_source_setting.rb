# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AddSsoLoginSourceSetting < ActiveRecord::Migration[8.1]
  def change
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    create_login_source_setting
    update_auth_sso
  end

  private

  def create_login_source_setting
    Setting.create_if_not_exists(
      title:       'SSO login source',
      name:        'auth_sso_login_source',
      area:        'Security::ThirdPartyAuthentication::SSO',
      description: 'Defines which source Zammad reads the user login of an SSO request from. Any other source is ignored.',
      options:     {
        form: [
          {
            display:   'SSO login source',
            null:      false,
            name:      'auth_sso_login_source',
            tag:       'select',
            options:   {
              'any'                     => 'Any (REMOTE_USER, Remote-User, X-Forwarded-User)',
              'remote_user_variable'    => 'REMOTE_USER variable',
              'remote_user_header'      => 'Remote-User header',
              'x_forwarded_user_header' => 'X-Forwarded-User header',
            },
            translate: true,
          },
        ],
      },
      preferences: {
        permission:             ['admin.security'],
        validations:            ['Setting::Validation::SsoLoginSource'],
        online_service_disable: true,
      },
      state:       'any',
      frontend:    false
    )
  end

  def update_auth_sso
    setting = Setting.find_by(name: 'auth_sso')
    return if !setting

    setting.description       = 'Enables button for user authentication via %s. The button will redirect to /auth/sso on user interaction. The allowed IP addresses are matched against the client address of each SSO request. The login source defines where Zammad reads the user login from; all other sources are ignored.'
    setting.preferences[:sub] = %w[auth_sso_trusted_ips auth_sso_login_source]
    setting.save!
  end
end
