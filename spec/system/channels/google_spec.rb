# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Manage > Channels > Google Email', time_zone: 'Europe/London', type: :system do
  let(:client_id)     { SecureRandom.uuid }
  let(:client_secret) { SecureRandom.urlsafe_base64(40) }
  let(:callback_url)  { "#{Setting.get('http_type')}://#{Setting.get('fqdn')}#{Rails.configuration.api_path}/external_credentials/google/callback" }

  context 'without an existing app configuration' do
    before do
      visit '#channels/google'
    end

    it 'creates a new app configuration' do
      find('.btn--success', text: 'Connect Google App').click

      in_modal do
        fill_in 'client_id', with: client_id
        fill_in 'client_secret', with: client_secret

        check_input_field_value('callback_url', callback_url, attr: 'id')

        click_on 'Submit'
      end

      expect(ExternalCredential.last).to have_attributes(
        name:        'google',
        credentials: include(client_id:, client_secret:)
      )
    end
  end

  context 'with an existing app configuration' do
    let(:external_credential) { create(:google_credential) }

    before do
      external_credential
    end

    # includes initial setup
    context 'when editing an account' do
      let(:channel) do
        create(:google_channel, active: false)
          .tap do |channel|
            channel.options[:inbound][:options].merge! folder: folder1, keep_on_server: true
            channel.save!
          end
      end

      let(:state)   { Ticket::State.find_by(name: 'open') }
      let(:folder1) { 'Folder1' }
      let(:folder2) { 'Folder2' }

      before do
        channel

        allow_any_instance_of(Channel).to receive(:refresh_xoauth2!).and_return(true)
        allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok' })
      end

      context 'when editing a freshly added account' do
        before do
          visit "#channels/google/#{channel.id}"
        end

        context 'when no emails exist' do
          before do
            allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok', content_messages: 0 })
          end

          it 'does not display archive dialog but saves channel' do
            in_modal do
              fill_in 'options::folder', with: folder2
              click_on 'Submit'
            end

            expect(channel.reload).to have_attributes(
              active:  true,
              options: include(inbound: include(options: include(folder: folder2)))
            )
          end
        end

        context 'when some emails exist' do
          before do
            allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok', content_messages: 123 })
          end

          it 'displays inbound configuration dialog' do
            visit "#channels/google/#{channel.id}"

            in_modal do
              fill_in 'options::folder', with: folder2
              set_select_field_label('options::keep_on_server', 'no')

              click_on 'Submit'
            end

            in_modal do
              set_select_field_value('options::archive_state_id', state.id.to_s)
              set_date_field_value('options::archive_before', '12/01/2024')
              click_on 'Submit'
            end

            expect(channel.reload).to have_attributes(
              active:  true,
              options: include(
                inbound: include(
                  options: include(
                    folder:           folder2,
                    keep_on_server:   false,
                    archive:          true,
                    archive_state_id: state.id.to_s,
                    archive_before:   '2024-12-01T08:00:00.000Z'
                  ),
                ),
              ),
            )
          end
        end
      end

      context 'when editing an existing channel' do
        before do
          channel.options[:inbound][:options]
            .merge!(archive: true, archive_state_id: state.id.to_s, archive_before: '2024-12-01T08:00:00.000Z')
          channel.save!

          allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok', content_messages: 0 })
          visit '#channels/google'
          find('.js-editInbound', text: 'Edit').click
        end

        it 'displays inbound configuration dialog' do
          in_modal do
            expect(page).to have_field('options::folder', with: folder1)
            check_select_field_value('options::keep_on_server', 'true')

            fill_in 'options::folder', with: folder2
            set_select_field_label('options::keep_on_server', 'no')

            click_on 'Submit'
          end

          in_modal do
            check_switch_field_value('options::archive', true)
            check_select_field_value('options::archive_state_id', state.id.to_s)
            check_date_field_value('options::archive_before', '12/01/2024')

            click '.js-switch'

            click_on 'Submit'
          end

          expect(channel.reload).to have_attributes(
            active:  false,
            options: include(
              inbound: include(
                options: include(
                  folder:           folder2,
                  keep_on_server:   false,
                  archive:          false,
                  archive_state_id: state.id.to_s,
                  archive_before:   '2024-12-01T08:00:00.000Z'
                ),
              ),
            ),
          )
        end
      end
    end

    context 'with Google notification delivery', authenticated_as: :user do
      let(:user)                 { create(:user, roles: [create(:role, permission_names: ['admin.channel_google'])]) }
      let(:notification_channel) { create(:email_notification_channel, :google, active: false) }

      let(:send_as_hint) { 'add it as a send-as alias in Google first' }

      before do
        Service::System::ActivateEmailNotificationChannel.execute(channel: notification_channel)
      end

      it 'shows the notification section to an admin of the Google channel only' do
        visit '#channels/google'

        within :active_content do
          expect(page).to have_css('h2', text: 'Email Notification')
            .and have_text('notifications@example.com')
            .and have_text(Setting.get('notification_sender'))
            .and have_css('.js-notificationConnect', text: 'Reauthenticate Google notifications')
        end
      end

      context 'when the list of accounts reloads' do
        before { create(:google_channel) }

        it 'keeps the notification section while its own request is pending' do
          visit '#channels/google'

          within :active_content do
            expect(page).to have_css('.js-notificationConnect')

            # From here on the request of the section never answers.
            page.execute_script(<<~JS)
              const request = App.Ajax.request
              App.Ajax.request = (args) => { if (!args.url.endsWith('/channels_email_notification')) return request(args) }
            JS

            click '.js-disable'

            expect(page).to have_css('.js-enable').and have_css('.js-notificationConnect')
          end
        end
      end

      context 'when returning from the sign-in' do
        let(:suggestion) { '#{config.product_name} <notifications@example.com>' } # rubocop:disable Lint/InterpolationCheck

        before { visit "#channels/google/notification/#{notification_channel.id}" }

        it 'suggests the product name with the address of the mailbox and saves it on confirmation' do
          in_modal do
            expect(page).to have_text('Notification Sender').and have_text(send_as_hint)
            check_input_field_value('notification_sender', suggestion)

            click_on 'Submit'
          end

          expect(page).to have_no_css('.modal')
          expect(Setting.find_by(name: 'notification_sender').state_current['value']).to eq(suggestion)
        end

        it 'keeps the sender in step with a later change of the product name' do
          in_modal { click_on 'Submit' }

          expect(page).to have_no_css('.modal')

          Setting.set('product_name', 'ACME Support')

          expect(Setting.get('notification_sender')).to eq('"ACME Support" <notifications@example.com>')
        end

        it 'keeps the sender when the admin cancels' do
          expect { in_modal { click_on 'Cancel & Go Back' } }.not_to change { Setting.get('notification_sender') }
        end
      end

      it 'shows the hint of the provider with the sender setting' do
        visit '#channels/google'
        click_on 'Settings'

        within :active_content do
          expect(page).to have_css('#notification_sender .js-providerHint', text: send_as_hint)
        end
      end
    end

    context 'with SMTP notification delivery' do
      it 'shows no hint of a provider with the sender setting' do
        visit '#channels/google'
        click_on 'Settings'

        within :active_content do
          expect(page).to have_css('#notification_sender')
          expect(page).to have_no_css('.js-providerHint')
        end
      end

      context 'when returning from a sign-in that could not be used' do
        let(:reason) { 'Authentication failed. (smtp.gmail.com: 535 5.7.139 see https://example.com/help)' }

        before do
          visit "#channels/google/error/notification_failed/param/#{CGI.escapeURIComponent(reason)}"
        end

        it 'shows the reason and returns to the channel page' do
          in_modal do
            expect(page).to have_text('Notification sign-in failed').and have_text(reason)

            click_on 'Close'
          end

          expect(page).to have_no_css('.modal')
          expect(page).to have_current_route(%r{/#channels/google\z})
        end
      end

      context 'when opening the return of a sign-in whose channel does not deliver' do
        let(:notification_channel) { create(:email_notification_channel, :google, active: false) }

        before do
          create(:google_channel)

          visit "#channels/google/notification/#{notification_channel.id}"
        end

        it 'forgets the channel, so no sender dialog opens once it delivers again' do
          within :active_content do
            expect(page).to have_css('.js-notificationConnect', text: 'Add Google notifications')
          end

          expect(page).to have_current_route(%r{/#channels/google\z})

          Service::System::ActivateEmailNotificationChannel.execute(channel: notification_channel)

          within :active_content do
            click '.js-disable'

            expect(page).to have_css('.js-notificationConnect', text: 'Reauthenticate Google notifications')
          end

          expect(page).to have_no_css('.modal')
        end
      end
    end
  end
end
