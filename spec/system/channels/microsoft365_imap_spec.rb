# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Manage > Channels > Microsoft 365 IMAP Email', time_zone: 'Europe/London', type: :system do
  let(:client_id)     { SecureRandom.uuid }
  let(:client_secret) { SecureRandom.urlsafe_base64(40) }
  let(:client_tenant) { SecureRandom.uuid }
  let(:callback_url)  { "#{Setting.get('http_type')}://#{Setting.get('fqdn')}#{Rails.configuration.api_path}/external_credentials/microsoft365/callback" }

  context 'without an existing app configuration' do
    before do
      visit '#channels/microsoft365'
    end

    it 'creates a new app configuration' do
      find('.btn--success', text: 'Connect Microsoft 365 App').click

      in_modal do
        fill_in 'client_id', with: client_id
        fill_in 'client_secret', with: client_secret
        fill_in 'client_tenant', with: client_tenant

        check_input_field_value('callback_url', callback_url, attr: 'id')

        click_on 'Submit'
      end

      expect(ExternalCredential.last).to have_attributes(
        name:        'microsoft365',
        credentials: include(client_id:, client_secret:, client_tenant:)
      )
    end
  end

  context 'with an existing app configuration' do
    let(:external_credential) { create(:microsoft365_credential) }

    before do
      external_credential
    end

    # includes initial setup
    context 'when editing an account' do
      let(:channel) do
        create(:microsoft365_channel, active: false)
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
          visit "#channels/microsoft365/#{channel.id}"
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
            visit "#channels/microsoft365/#{channel.id}"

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
          visit '#channels/microsoft365'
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

    context 'with Microsoft 365 notification delivery from a shared mailbox' do
      let(:notification_channel) do
        create(:email_notification_channel,
               active:  false,
               options: {
                 outbound: {
                   adapter: 'smtp',
                   options: { host: 'smtp.office365.com', port: 587, user: 'delegate@example.com', authentication: 'xoauth2', ssl_verify: true, shared_mailbox: 'shared@example.com' },
                 },
                 auth:     { provider: 'microsoft365', type: 'XOAUTH2', access_token: 'token', refresh_token: 'refresh', client_id: 'id', client_secret: 'secret' },
               })
      end

      before do
        Service::System::ActivateEmailNotificationChannel.execute(channel: notification_channel)

        visit '#channels/microsoft365'
      end

      it 'shows the shared mailbox and offers it again for the sign-in' do
        within :active_content do
          expect(page).to have_css('h2', text: 'Email Notification')
            .and have_text('delegate@example.com')
            .and have_text('shared@example.com')
            .and have_css('.js-notificationConnect', text: 'Reauthenticate IMAP notifications')
            .and have_css('.js-notificationConnectHve', text: 'Add HVE notifications')

          click '.js-notificationConnect'
        end

        in_modal do
          check_select_field_value('mailbox_type', 'shared')
          check_input_field_value('shared_mailbox', 'shared@example.com')

          set_select_field_value('mailbox_type', 'user')

          expect(page).to have_no_css('[name="shared_mailbox"]')
        end
      end
    end

    context 'with Microsoft 365 HVE notification delivery' do
      let(:admin_email) { User.find_by(login: 'admin@example.com').email }
      let(:auth)        { { provider: 'microsoft365_hve', type: 'XOAUTH2', client_tenant: 'example.com', access_token: 'hve_token', expires_in: 3599, created_at: Time.zone.now } }

      before do
        allow(ExternalCredential::Microsoft365HVE).to receive(:request_token).and_return(auth)
        allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })

        visit '#channels/microsoft365'
      end

      it 'connects an HVE account with an internal test recipient', :aggregate_failures do
        within :active_content do
          click '.js-notificationConnectHve'
        end

        in_modal do
          expect(page).to have_text('internal-only email server')
            .and have_link(href: 'https://admin-docs.zammad.org/en/latest/channels/microsoft365/hve.html')
          expect(page).to have_no_text('sending limits')

          check_input_field_value('test_address', admin_email)
          fill_in 'address', with: 'hve@example.com'

          click_on 'Connect'
        end

        in_modal do
          expect(page).to have_text('Microsoft may reject notifications from another address than the address of the HVE account.')

          click_on 'Cancel & Go Back'
        end

        within :active_content do
          expect(page).to have_text('smtp.hve.mx.microsoft')
            .and have_text('Internal email server')
            .and have_css('.js-notificationConnect', text: 'Add IMAP notifications')
            .and have_css('.js-notificationConnectHve', text: 'Reauthenticate HVE notifications')
        end

        expect(EmailHelper::Probe).to have_received(:outbound).with(anything, Setting.get('notification_sender'), system_bcc: false, recipient: admin_email)
      end

      # A dropped connection answers with status 0 and an empty body.
      def drop_hve_request
        page.execute_script(<<~JS)
          const request = App.Ajax.request
          App.Ajax.request = (args) => args.url.endsWith('/channels_microsoft365_notification_hve') ? args.error({ status: 0, responseText: '' }) : request(args)
        JS
      end

      it 'stays usable after a reply without a JSON body' do
        within :active_content do
          click '.js-notificationConnectHve'
        end

        in_modal do
          fill_in 'address', with: 'hve@example.com'

          drop_hve_request
          click_on 'Connect'

          expect(page).to have_css('.alert--danger', text: 'The changes could not be saved.', count: 1)
            .and have_button('Connect')
        end
      end

      it 'takes the mark of a missing field away once it is filled' do
        within :active_content do
          click '.js-notificationConnectHve'
        end

        in_modal do
          click_on 'Connect'

          expect(page).to have_css('.form-group.has-error [name=address]')

          fill_in 'address', with: 'hve@example.com'

          drop_hve_request
          click_on 'Connect'

          expect(page).to have_css('.alert--danger', text: 'The changes could not be saved.')
            .and have_no_css('.has-error')
        end
      end
    end
  end
end
