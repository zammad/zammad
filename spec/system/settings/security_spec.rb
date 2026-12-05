# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'system/examples/settings_tabs_routing_examples'

RSpec.describe 'Manage > Settings > Security', type: :system do
  describe 'Manage Two-Factor Authentication' do
    before do
      visit '/#settings/security'

      within :active_content do
        click 'a[href="#two_factor_auth"]'
      end
    end

    shared_examples 'switching a method on and off' do |method|
      let(:method_setting)  { "two_factor_authentication_method_#{method}" }
      let(:method_checkbox) { "setting-#{method_setting}" }

      it "switches #{method} method on and off" do
        expect(Setting.find_by(name: method_setting).state_current['value']).to be(false)

        click "label[for='#{method_checkbox}']"

        wait_for_setting(method_setting, true)
        expect(Setting.find_by(name: method_setting).state_current['value']).to be(true)

        click "label[for='#{method_checkbox}']"

        wait_for_setting(method_setting, false)
        expect(Setting.find_by(name: method_setting).state_current['value']).to be(false)
      end
    end

    shared_examples 'configuring a user role setting' do |setting|
      let(:setting_name) { "two_factor_authentication_#{setting}" }

      it "configures a user role setting #{setting}" do
        click "[data-attribute-name='#{setting_name}'] .columnSelect-column--sidebar .columnSelect-option", exact_text: 'Customer'
        click "##{setting_name} .btn--primary"

        wait.until { Setting.get(setting_name).include?(Role.find_by(name: 'Customer').id.to_s) }
        expect(Setting.find_by(name: setting_name).state_current['value']).to include(
          Role.find_by(name: 'Customer').id.to_s
        )

        click "[data-attribute-name='#{setting_name}'] .columnSelect-column--selected .columnSelect-option", exact_text: 'Customer'
        click "##{setting_name} .btn--primary"

        wait.until { Setting.get(setting_name).exclude?(Role.find_by(name: 'Customer').id.to_s) }
        expect(Setting.find_by(name: setting_name).state_current['value']).not_to include(
          Role.find_by(name: 'Customer').id.to_s
        )
      end
    end

    context 'with authenticator app method' do
      it_behaves_like 'switching a method on and off', 'authenticator_app'
    end

    context 'with recovery codes' do
      let(:method_setting) { 'two_factor_authentication_recovery_codes' }

      it 'allows to switch recovery codes on and off' do
        expect(Setting.find_by(name: method_setting).state_current['value']).to be(true)

        within "##{method_setting}" do
          select 'no', from: method_setting
          click_on 'Submit'
        end

        expect(Setting.find_by(name: method_setting).state_current['value']).to be(false)

        within "##{method_setting}" do
          select 'yes', from: method_setting
          click_on 'Submit'
        end

        expect(Setting.find_by(name: method_setting).state_current['value']).to be(true)
      end
    end

    context 'with enforcing setup to certain user roles' do
      it_behaves_like 'configuring a user role setting', 'enforce_role_ids'
    end
  end

  describe 'configure third-party applications' do
    shared_examples 'for third-party applications button in login page' do |**args|
      context "for third-party applications button in login page #{args.to_s if args.any?}", authenticated_as: false do
        let(:display_name) { args[:display_name] || app_name }

        before do
          Setting.set("#{app_setting}_credentials", { display_name: args[:display_name] }) if args[:display_name]
        end

        context 'when feature is on' do
          before { Setting.set(app_setting, true) }

          it 'has authentication button in login page' do
            visit 'login'
            expect(page).to have_button(display_name)
          end
        end

        context 'when feature is off' do
          before { Setting.set(app_setting, false) }

          it 'does not have authentication button in login page' do
            visit 'login'
            expect(page).to have_css('#login')
            expect(page).to have_no_button(display_name)
          end
        end
      end
    end

    shared_examples 'for third-party applications settings' do
      context 'for third-party applications settings', authenticated_as: true do
        let(:app_checkbox) { "setting-#{app_setting}" }

        context 'when app is turned on in setting page' do
          before do
            Setting.set(app_setting, false)
            visit '/#settings/security'

            within :active_content do
              click 'a[href="#third_party_auth"]'
            end

            check app_checkbox, allow_label_click: true
            await_empty_ajax_queue
          end

          it 'sets settings to be true' do
            expect(Setting.get(app_setting)).to be_truthy
          end
        end

        context 'when app is turned off in setting page' do
          before do
            Setting.set(app_setting, true)
            visit '/#settings/security'

            within :active_content do
              click 'a[href="#third_party_auth"]'
            end

            uncheck app_checkbox, allow_label_click: true
            await_empty_ajax_queue
          end

          it 'sets settings to be false' do
            expect(Setting.get(app_setting)).to be_falsey
          end
        end
      end
    end

    shared_examples 'Display callback urls for third-party applications #3622' do
      def callback_url
        page.evaluate_script("$('[data-name=#{app_setting}]').closest('.page-header').parent().find('[data-attribute-name=callback_url] input').val()")
      end

      context 'Display callback urls for third-party applications #3622', authenticated_as: true do
        before do
          visit '/#settings/security'
          within :active_content do
            click 'a[href="#third_party_auth"]'
          end
        end

        it 'does have a filled callback url' do
          expect(callback_url).to be_present
        end
      end
    end

    shared_examples 'configuring the role mapping' do |credentials:, reloads_browser: false|
      context 'for the role mapping', authenticated_as: true do
        let(:credentials_setting) { "#{app_setting}_credentials" }
        let(:agent_role)          { Role.find_by(name: 'Agent') }
        let(:customer_role)       { Role.find_by(name: 'Customer') }
        let(:role_mapping)        { {} }
        let(:saving_reloads)      { reloads_browser }

        # Without validation, e.g. the TLS check of SAML would reach out to the identity provider.
        before do
          setting = Setting.find_by(name: credentials_setting)
          setting.state_current = { value: credentials.merge('role_mapping' => role_mapping) }
          setting.save!(validate: false)
        end

        def open_credentials
          visit '/#settings/security'

          within :active_content do
            click 'a[href="#third_party_auth"]'
          end

          find("form[data-name='#{credentials_setting}']")
        end

        def pick_role(row, name)
          row.find('.js-input').click
          row.find(".js-option[data-display-name='#{name}']").click
        end

        def saved_role_mapping
          Setting.get(credentials_setting)['role_mapping']
        end

        def submit_credentials
          within("form[data-name='#{credentials_setting}']") { click_on 'Submit' }
          await_empty_ajax_queue
          return if !saving_reloads

          in_modal { click_on 'Continue session' }
        end

        it 'saves values mapped to roles together with the credentials' do
          within open_credentials do
            fill_in 'role_mapping::attribute', with: 'zammad_roles'
            click_on 'Add'

            row = find('.js-row')
            row.find('.js-key').fill_in with: 'zammad-agent'
            pick_role(row, 'Agent')
            pick_role(row, 'Customer')

            select 'Deny login', from: 'role_mapping::unmatched'
          end

          submit_credentials

          expect(Setting.get(credentials_setting)).to include(credentials).and include(
            'role_mapping' => {
              'attribute' => 'zammad_roles',
              'map'       => { 'zammad-agent' => [agent_role.id, customer_role.id] },
              'unmatched' => 'deny',
            }
          )
        end

        context 'with an existing role mapping' do
          let(:role_mapping) { { 'attribute' => 'zammad_roles', 'map' => { 'zammad-agent' => [agent_role.id, customer_role.id] }, 'unmatched' => 'deny' } }

          it 'shows the mapped roles' do
            within open_credentials do
              expect(page).to have_field('role_mapping::attribute', with: 'zammad_roles')
              expect(find('.js-row .js-key').value).to eq('zammad-agent')
              expect(find('.js-row')).to have_css('.token', text: 'Agent').and have_css('.token', text: 'Customer')
            end
          end

          it 'removes a role and a mapping' do
            within open_credentials do
              within '.js-row .token', text: 'Customer' do
                find('.js-remove').click
              end
            end

            submit_credentials
            expect(saved_role_mapping['map']).to eq('zammad-agent' => [agent_role.id])

            within open_credentials do
              click_on 'Remove'
            end

            submit_credentials
            expect(saved_role_mapping['map']).to eq({})
          end
        end

        it 'rejects a value without a role' do
          within open_credentials do
            fill_in 'role_mapping::attribute', with: 'zammad_roles'
            click_on 'Add'
            find('.js-row .js-key').fill_in with: 'zammad-agent'
            click_on 'Submit'
          end

          expect(page).to have_text('Each role mapping needs a value and at least one role.')
          expect(saved_role_mapping).to be_blank
        end
      end
    end

    describe 'Authentication via Facebook' do
      let(:app_name)    { 'Facebook' }
      let(:app_setting) { 'auth_facebook' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via Github' do
      let(:app_name) { 'GitHub' }
      let(:app_setting) { 'auth_github' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via GitLab' do
      let(:app_name) { 'GitLab' }
      let(:app_setting) { 'auth_gitlab' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via Google' do
      let(:app_name) { 'Google' }
      let(:app_setting) { 'auth_google_oauth2' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via LinkedIn' do
      let(:app_name) { 'LinkedIn' }
      let(:app_setting) { 'auth_linkedin' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via Microsoft' do
      let(:app_name) { 'Microsoft' }
      let(:app_setting) { 'auth_microsoft_office365' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via SAML' do
      let(:app_name) { 'SAML' }
      let(:app_setting) { 'auth_saml' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications button in login page', display_name: 'Security Assertion Markup Language'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
      include_examples 'configuring the role mapping', credentials: {
        'idp_sso_target_url'     => 'http://idp.example.com/sso',
        'idp_slo_service_url'    => 'http://idp.example.com/slo',
        'idp_cert'               => 'certificate',
        'name_identifier_format' => 'urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress',
      }, reloads_browser: true
    end

    describe 'Authentication via OpenID Connect' do
      let(:app_name)    { 'OpenID Connect' }
      let(:app_setting) { 'auth_openid_connect' }

      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
      include_examples 'configuring the role mapping', credentials: {
        'identifier' => 'zammad',
        'issuer'     => 'https://idp.example.com/realms/zammad',
      }
    end

    describe 'Authentication via SSO' do
      let(:app_name)    { 'SSO' }
      let(:app_setting) { 'auth_sso' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'

      context 'with the trusted IPs warning', authenticated_as: true do
        let(:warning) { 'The list of allowed SSO IP addresses is empty' }
        let(:sso_enabled) { true }
        let(:trusted_ips) { '' }

        before do
          Setting.set('auth_sso', sso_enabled)
          Setting.set('auth_sso_trusted_ips', trusted_ips)

          visit '/#settings/security'

          within :active_content do
            click 'a[href="#third_party_auth"]'
          end
        end

        it 'shows the warning while the list is empty and hides it once the list is saved' do
          within :active_content do
            expect(page).to have_text(warning)

            within 'form[data-name="auth_sso"]' do
              fill_in 'auth_sso_trusted_ips', with: '10.0.0.0/8'
              click_on 'Submit'
            end

            expect(page).to have_no_text(warning)
          end

          wait.until { Setting.get('auth_sso_trusted_ips') == '10.0.0.0/8' }
          expect(Setting.get('auth_sso_trusted_ips')).to eq('10.0.0.0/8')
        end

        it 'keeps the warning when the list is rejected' do
          within :active_content do
            within 'form[data-name="auth_sso"]' do
              fill_in 'auth_sso_trusted_ips', with: 'not-an-ip'
              click_on 'Submit'
            end
          end

          expect(page).to have_text("'not-an-ip' is not a valid IP address or CIDR range.")

          within :active_content do
            expect(page).to have_text(warning)
          end
        end

        context 'when the list is filled' do
          let(:trusted_ips) { '10.0.0.0/8' }

          it 'does not show the warning' do
            within :active_content do
              expect(page).to have_field('auth_sso_trusted_ips')
              expect(page).to have_no_text(warning)
            end
          end
        end

        context 'when SSO is disabled' do
          let(:sso_enabled) { false }

          it 'shows the warning only after SSO is switched on' do
            within :active_content do
              expect(page).to have_field('auth_sso_trusted_ips')
              expect(page).to have_no_text(warning)

              check 'setting-auth_sso', allow_label_click: true

              expect(page).to have_text(warning)
            end
          end
        end
      end

      context 'with the login source', authenticated_as: true do
        before do
          visit '/#settings/security'

          within :active_content do
            click 'a[href="#third_party_auth"]'
          end
        end

        it 'shows the login source below the allowed IP addresses in the same form', :aggregate_failures do
          within :active_content do
            within 'form[data-name="auth_sso"]' do
              expect(page).to have_css('[data-attribute-name="auth_sso_trusted_ips"] ~ [data-attribute-name="auth_sso_login_source"]')
              expect(page).to have_button('Submit', count: 1)
            end
          end
        end

        it 'saves the allowed IP addresses and the login source with one submit', :aggregate_failures do
          within :active_content do
            within 'form[data-name="auth_sso"]' do
              fill_in 'auth_sso_trusted_ips', with: '10.0.0.0/8'
              select 'X-Forwarded-User header', from: 'auth_sso_login_source'
              click_on 'Submit'
            end
          end

          wait.until { Setting.get('auth_sso_login_source') == 'x_forwarded_user_header' }
          expect(Setting.get('auth_sso_trusted_ips')).to eq('10.0.0.0/8')
          expect(Setting.get('auth_sso_login_source')).to eq('x_forwarded_user_header')
        end
      end
    end

    describe 'Authentication via Twitter' do
      let(:app_name) { 'Twitter' }
      let(:app_setting) { 'auth_twitter' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end

    describe 'Authentication via Weibo' do
      let(:app_name) { 'Weibo' }
      let(:app_setting) { 'auth_weibo' }

      include_examples 'for third-party applications button in login page'
      include_examples 'for third-party applications settings'
      include_examples 'Display callback urls for third-party applications #3622'
    end
  end

  describe 'tab routing' do
    it_behaves_like 'routing settings page tabs', 'security', %w[base password two_factor_auth]
  end
end
