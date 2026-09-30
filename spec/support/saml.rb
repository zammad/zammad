# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module ZammadSpecSupportSAML

  # Returns the ID of the client, e.g. to assign client roles to the user.
  def saml_configure_keycloak(zammad_saml_metadata:, saml_client_json:)
    keycloak_recreate_client(client_id: zammad_saml_metadata, client_json: saml_client_json)
  end

  def saml_configure_zammad(saml_base_url:, saml_realm_zammad_descriptor:, name_identifier_format: nil, uid_attribute: nil, idp_slo_service_url: true, security: nil)
    # Setup Zammad SAML authentication.
    response = UserAgent.get(saml_realm_zammad_descriptor)
    raise 'No Zammad realm descriptor found' if !response.success?

    match = response.body.match(%r{<ds:X509Certificate>(?<cert>.+)</ds:X509Certificate>})
    raise 'No X509Certificate found' if !match[:cert]

    auth_saml_credentials =
      {
        display_name:           'SAML',
        idp_sso_target_url:     "#{saml_base_url}/realms/zammad/protocol/saml",
        idp_cert:               "-----BEGIN CERTIFICATE-----\n#{match[:cert]}\n-----END CERTIFICATE-----",
        name_identifier_format: name_identifier_format || 'urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress',
      }
    auth_saml_credentials[:idp_slo_service_url] = "#{saml_base_url}/realms/zammad/protocol/saml" if idp_slo_service_url
    auth_saml_credentials[:uid_attribute] = uid_attribute if uid_attribute

    if security.present?
      auth_saml_credentials[:security]           = 'on'
      auth_saml_credentials[:certificate]        = security[:cert]
      auth_saml_credentials[:private_key]        = security[:key]
      auth_saml_credentials[:private_key_secret] = ''
    end

    # Disable setting validation. We have an explicit test for this.
    setting = Setting.find_by(name: 'auth_saml_credentials')
    setting.state_current = { value: auth_saml_credentials }
    setting.save!(validate: false)

    Setting.set('auth_saml', true)
  end

  def saml_login_keycloak
    keycloak_login(path: %r{/realms/zammad/protocol/saml\?SAMLRequest=.+})
  end

  # The same for specs of type :playwright.
  def saml_sign_in_keycloak
    expect(page).to have_url(%r{/realms/zammad/protocol/saml\?SAMLRequest=.+})
    # Firefox drops a submit while the login page is still loading.
    page.wait_for_load_state

    # Keycloak names it "Username or email" or "Username", depending on the realm.
    page.get_by_label('Username').fill('john.doe')
    page.get_by_label('Password', exact: true).fill('test')
    page.get_by_role('button', name: 'Sign In', exact: true).click

    expect(page).to not_have_url(%r{/realms/zammad/})
  end

end

RSpec.configure do |config|
  config.include ZammadSpecSupportSAML, integration_standalone: :saml
end

# Keycloak and Zammad set up for each other, for specs of type :playwright.
RSpec.shared_context 'when signing in via Keycloak SAML' do
  let(:zammad_base_url)              { PlaywrightNative::AppServer.url }
  let(:zammad_saml_metadata)         { "#{zammad_base_url}/auth/saml/metadata" }
  let(:saml_base_url)                { ENV['KEYCLOAK_BASE_URL'] }
  let(:saml_client_json)             { Rails.root.join('test/data/saml/zammad-client.json').read.gsub('#ZAMMAD_BASE_URL', zammad_base_url) }
  let(:saml_realm_zammad_descriptor) { "#{saml_base_url}/realms/zammad/protocol/saml/descriptor" }
  let(:saml_realm_zammad_accounts)   { "#{saml_base_url}/realms/zammad/account" }

  before do
    saml_configure_keycloak(zammad_saml_metadata:, saml_client_json:)
    saml_configure_zammad(saml_base_url:, saml_realm_zammad_descriptor:)
  end
end
