# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Manage > Channels > Email > Notification sender settings', type: :system do
  let(:smtp_configuration) { { host: 'smtp.example.com', user: 'zammad', password: 'secret' } }

  def notification_block
    channel = Channel.find_by(area: 'Email::Notification', active: true)

    find(".action[data-id='#{channel.id}'] table.key-value")
  end

  before do
    setup

    visit '#channels/email'
  end

  context 'when the sender was verified with an address of the admin' do
    let(:setup) do
      Service::System::SetEmailNotificationConfiguration.execute(adapter: 'smtp', new_configuration: smtp_configuration, internal_only: true)
    end

    it 'shows the sender as internal-only' do
      expect(notification_block).to have_css('tr', text: %r{Internal email server\s+yes})
    end
  end

  context 'when the sender passed the usual check' do
    let(:setup) do
      Service::System::SetEmailNotificationConfiguration.execute(adapter: 'smtp', new_configuration: smtp_configuration)
    end

    it 'shows no mark' do
      expect(notification_block).to have_css('tr', text: %r{Protocol\s+smtp})
        .and have_no_text('Internal email server')
    end
  end

  context 'when a provider sign-in delivers the notifications' do
    let(:setup) do
      channel = create(:email_notification_channel, active: false, options: {
                         outbound: { adapter: 'smtp', options: { host: 'smtp.gmail.com', port: 587, user: 'zammad@example.com', authentication: 'xoauth2' } },
                         auth:     { provider: 'google', type: 'XOAUTH2', access_token: 'token', refresh_token: 'refresh', client_id: 'id', client_secret: 'secret' },
                       })

      Service::System::ActivateEmailNotificationChannel.execute(channel:)
    end

    it 'switches back to sendmail' do
      find('.js-editNotificationOutbound').click

      in_modal do
        find('[name=adapter] option[value=sendmail]').select_option

        click_on 'Continue'
      end

      expect(Channel.find_by(area: 'Email::Notification', active: true).options).to include(outbound: include(adapter: 'sendmail'))
    end

    it 'asks for SMTP or sendmail before it continues' do
      find('.js-editNotificationOutbound').click

      in_modal disappears: false do
        expect(page).to have_field('adapter', with: '')
          .and have_css('[name=adapter] option:first-child', text: 'Select notification channel…')

        click_on 'Continue'

        # With the empty option first, the browser itself refuses to submit the required select.
        expect(page).to have_css('[name=adapter]:required:invalid')
          .and have_no_css('.js-test', visible: :visible)
      end
    end

    context 'when it took over from SMTP' do
      let(:provider_channel) { Channel.find_by(area: 'Email::Notification', active: true) }
      let(:setup) do
        Service::System::SetEmailNotificationConfiguration.execute(adapter: 'smtp', new_configuration: smtp_configuration)

        super()
      end

      before do
        provider_channel

        allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })
      end

      it 'switches back to SMTP without entering its setup again' do
        find('.js-editNotificationOutbound').click

        in_modal disappears: true do
          find('[name=adapter] option[value=smtp]').select_option

          expect(page).to have_field('options::host', with: 'smtp.example.com')
            .and have_field('options::user', with: 'zammad')

          click_on 'Continue'
        end

        expect(Channel.find_by(area: 'Email::Notification', active: true).options)
          .to include(outbound: include(adapter: 'smtp', options: include(smtp_configuration)))
        expect(provider_channel.reload).to have_attributes(active: false, options: include(auth: include(provider: 'google')))
      end
    end
  end

  context 'when sendmail took over from SMTP' do
    let(:setup) do
      Service::System::SetEmailNotificationConfiguration.execute(adapter: 'smtp', new_configuration: smtp_configuration)
      Service::System::SetEmailNotificationConfiguration.execute(adapter: 'sendmail', new_configuration: {})
    end

    it 'offers the SMTP setup again' do
      find('.js-editNotificationOutbound').click

      in_modal disappears: false do
        expect(page).to have_field('adapter', with: 'sendmail')

        find('[name=adapter] option[value=smtp]').select_option

        expect(page).to have_field('options::host', with: 'smtp.example.com')
          .and have_field('options::user', with: 'zammad')
      end
    end
  end

  context 'when the sender uses sendmail' do
    let(:setup) do
      Service::System::SetEmailNotificationConfiguration.execute(adapter: 'sendmail', new_configuration: {})
    end

    it 'shows the protocol only' do
      expect(notification_block).to have_css('tr', text: %r{Protocol\s+sendmail})
        .and have_no_text('Internal email server')
        .and have_no_text('User')
        .and have_no_text('Host')
    end
  end
end
