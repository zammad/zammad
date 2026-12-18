# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'system/examples/security_keys_setup_examples'
require 'system/examples/authenticator_app_setup_examples'

RSpec.describe 'Profile > Password', authenticated_as: :user, type: :system do
  let(:user) { create(:customer, :with_valid_password) }

  describe 'visibility' do
    it 'not available if both two factor and password changing disabled' do
      password_and_authenticate(password: false, two_factor: false)

      visit 'profile/'
      expect(page).to have_link('Language')
      expect(page).to have_no_text('Password & Authentication')
    end

    it 'shows only password changing form if two factor disabled' do
      password_and_authenticate(password: true, two_factor: false)

      visit 'profile/password'

      expect(page)
        .to have_text('Change Your Password')
        .and have_no_text('Two-factor Authentication')
    end

    it 'shows only two factor if password changing disabled' do
      password_and_authenticate(password: false, two_factor: true)

      visit 'profile/password'

      expect(page)
        .to have_no_text('Change Your Password')
        .and have_text('Two-factor Authentication')
    end

    it 'shows two factor if another two factor method enabled' do
      password_and_authenticate(password: false, two_factor: false, alternative_two_factor: true)

      visit 'profile/password'

      expect(page)
        .to have_no_text('Change Your Password')
        .and have_text('Two-factor Authentication')
    end

    context 'when user has no two factor permission' do
      before do
        user.roles.each { |role| role.permission_revoke('user_preferences.two_factor_authentication') }
      end

      it 'not available if only two factor is enabled' do
        password_and_authenticate(password: false, two_factor: true)

        visit 'profile/'
        expect(page).to have_link('Language')
        expect(page).to have_no_text('Password & Authentication')
      end

      it 'shows only password changing form even if two factor enabled' do
        password_and_authenticate(password: true, two_factor: true)

        visit 'profile/password'

        expect(page)
          .to have_text('Change Your Password')
          .and have_no_text('Two-factor Authentication')
      end
    end

    def password_and_authenticate(password:, two_factor:, alternative_two_factor: false)
      Setting.set('two_factor_authentication_method_authenticator_app', two_factor)
      Setting.set('two_factor_authentication_method_security_keys', alternative_two_factor)
      Setting.set('two_factor_authentication_enforce_role_ids', [])
      Setting.set('user_show_password_login', password)
    end
  end

  context 'when changing password' do
    before do
      visit 'profile/password'
    end

    it 'when current password is wrong, show error' do
      fill_in 'password_old',         with: 'nonexisting'
      fill_in 'password_new',         with: 'some'
      fill_in 'password_new_confirm', with: 'some'

      click '.btn--primary'

      expect(page).to have_text 'The current password you provided is incorrect.'
    end

    it 'when new passwords do not match, show error' do
      fill_in 'password_old',         with: user.password_plain
      fill_in 'password_new',         with: 'some'
      fill_in 'password_new_confirm', with: 'some2'

      click '.btn--primary'

      expect(page).to have_text 'passwords do not match'
    end

    it 'when new password is invalid, show error' do
      fill_in 'password_old',         with: user.password_plain
      fill_in 'password_new',         with: 'some'
      fill_in 'password_new_confirm', with: 'some'

      click '.btn--primary'

      expect(page).to have_text 'Invalid password'
    end

    it 'changes the password right away and asks whether to sign out everywhere else', :aggregate_failures do
      new_password = generate(:password_valid)

      fill_in 'password_old',         with: user.password_plain
      fill_in 'password_new',         with: new_password
      fill_in 'password_new_confirm', with: new_password

      click '.btn--primary'

      expect(page).to have_text 'Password changed successfully!'

      in_modal disappears: true do
        expect(page).to have_text('Do you want to sign out everywhere else as well?')
        expect(page).to have_no_table

        click_on 'Stay signed in'
      end
    end
  end

  context 'when changing password with the permission to see the own devices' do
    let(:user)         { create(:agent, :with_valid_password) }
    let(:new_password) { generate(:password_valid) }

    def submit_new_password
      visit 'profile/password'

      fill_in 'password_old',         with: user.password_plain
      fill_in 'password_new',         with: new_password
      fill_in 'password_new_confirm', with: new_password

      click '.btn--primary'
    end

    it 'asks nothing when there is no other session', :aggregate_failures do
      submit_new_password

      expect(page).to have_text 'Password changed successfully!'
      expect(page).to have_no_css('.modal')
    end

    context 'with a personal access token and no other session' do
      before { create(:token, user: user) }

      it 'shows the token hint alone', :aggregate_failures do
        submit_new_password

        in_modal disappears: true do
          expect(page).to have_text('Your personal access tokens are not affected.')
          expect(page).to have_no_table
          expect(page).to have_no_button('Stay signed in')

          click_on 'OK'
        end
      end
    end

    context 'with another session' do
      let!(:other_session) { create(:active_session, user: user) }

      it 'lists it and signs it out once asked to', :aggregate_failures do
        submit_new_password

        in_modal disappears: true do
          expect(page).to have_text('Windows, Chrome')
          expect(PasswordHash.verified?(user.reload.password, new_password)).to be(true)

          click_on 'Sign out everywhere else'
        end

        expect(page).to have_text 'You are signed out everywhere else.'
        expect(Session).not_to exist(other_session.id)
      end

      # A second request aborts the first one, which is no failure: the server carries out both.
      it 'reports no failure when the button is clicked twice', :aggregate_failures do
        submit_new_password

        in_modal disappears: false do
          expect(page).to have_text('Windows, Chrome')
        end

        # Recorded, since the success message takes the place of an error message at once.
        page.execute_script("window.notifications = []; App.Event.bind('notify', (data) => window.notifications.push(data.type))")

        # In one step, so that the first request is still open when the second one starts.
        page.execute_script("const button = document.querySelector('.modal .js-submit'); button.click(); button.click()")

        expect(page).to have_text 'You are signed out everywhere else.'
        expect(page.evaluate_script('window.notifications')).to eq(['success'])
      end

      it 'keeps it when "Stay signed in" is clicked' do
        submit_new_password

        in_modal disappears: true do
          click_on 'Stay signed in'
        end

        expect(Session).to exist(other_session.id)
      end
    end

    context 'with another session and a personal access token, but without the permission to manage tokens' do
      let(:user) { create(:agent, :with_valid_password, roles: [create(:role, permission_names: %w[ticket.agent user_preferences.password user_preferences.device])]) }

      before do
        create(:active_session, user: user)
        create(:token, user: user)
      end

      it 'lists the session and directs to an administrator for the token', :aggregate_failures do
        submit_new_password

        in_modal disappears: true do
          expect(page).to have_text('Windows, Chrome')
          expect(page).to have_text('If you are in doubt about them, contact your administrator.')

          click_on 'Stay signed in'
        end
      end
    end
  end

  context 'when managing two factor authentication' do
    before do
      Setting.set('two_factor_authentication_method_authenticator_app', true)
      Setting.set('two_factor_authentication_recovery_codes', false)
      Setting.set('two_factor_authentication_enforce_role_ids', [])
    end

    context 'without a configured method' do
      before do
        visit 'profile/password'
      end

      it 'shows available method' do
        expect(page).to have_text('Authenticator App')
      end

      it 'allows to setup two factor authentication' do
        within('tr[data-two-factor-key="authenticator_app"]') do
          expect(page).to have_css('.icon.icon-small-dot')

          click '.js-action'

          find('a', text: 'Set Up').click
        end

        setup_authenticator_app_method(user: user, password_check: user.password_plain)

        within('tr[data-two-factor-key="authenticator_app"]') do
          expect(page).to have_css('.icon.icon-checkmark')
          expect(page).to have_text('Default')
        end
      end

      it 'does not show recovery codes button' do
        expect(page).to have_no_text('recovery codes')
      end
    end

    context 'with a configured method' do
      let(:recovery_codes_enabled) { true }

      before do
        Setting.set('two_factor_authentication_recovery_codes', recovery_codes_enabled)
        create(:user_two_factor_preference, :authenticator_app, user: user)

        visit 'profile/password'
      end

      it 'shows configured method as ready' do
        within('tr[data-two-factor-key="authenticator_app"]') do
          expect(page).to have_css('.icon.icon-checkmark')
          expect(page).to have_text('Default')
        end
      end

      it 'allows to remove an existing two factor authentication' do
        within('tr[data-two-factor-key="authenticator_app"]') do
          click '.js-action'

          find('a', text: 'Remove').click
        end

        in_modal do
          fill_in 'Password', with: user.password_plain

          click_on 'Remove'
        end

        within('tr[data-two-factor-key="authenticator_app"]') do
          expect(page).to have_css('.icon.icon-small-dot')
        end
      end

      it 'allows to regenerate recovery codes' do
        click '.js-generate-recovery-codes'

        in_modal do
          expect(page).to have_text('Generate recovery codes: Confirm Password')

          fill_in 'Password', with: user.password_plain

          click_on 'Next'
        end

        in_modal do
          expect(page).to have_text('Generate recovery codes: Save Codes')

          stored_codes_amount    = user.two_factor_preferences.recovery_codes.configuration[:codes].count
          displayed_codes_amount = find('.two-factor-auth code').text.tr("\n", ' ').split.count

          expect(stored_codes_amount).to eq(displayed_codes_amount)

          expect(page).to have_button("OK, I've saved my recovery codes")
        end
      end

      context 'when recovery codes disabled' do
        let(:recovery_codes_enabled) { false }

        it 'does not show recovery codes button if recovery codes disabled' do
          expect(page).to have_no_text('recovery codes')
        end
      end

      context 'with security keys method' do
        before do
          within('tr[data-two-factor-key="security_keys"]') do
            click '.js-action'

            find('a', text: 'Set Up').click
          end
        end

        include_examples 'security keys setup' do
          let(:current_user) { user }
        end
      end
    end
  end
end
