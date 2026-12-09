# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Email channel API endpoints', type: :request do
  let(:admin) { create(:admin) }

  describe 'POST /api/v1/channels_email_group/ID', aggregate_failures: true, authenticated_as: :admin do
    let(:channel) { create(:email_channel) }
    let(:email_address)       { create(:email_address, channel: channel) }
    let(:group)               { create(:group) }
    let(:group_email_address) { true }
    let(:params) do
      {
        group_id:            group.id,
        group_email_address: group_email_address,
      }
    end

    it 'updates channel group' do
      post "/api/v1/channels_email_group/#{channel.id}", params: params
      expect(response).to have_http_status(:ok)

      expect(channel.reload.group_id).to eq(group.id)
    end
  end

  describe 'POST /api/v1/channels_email/verify/ID', aggregate_failures: true, authenticated_as: :admin do
    let(:group) { create(:group) }
    let(:params) do
      {
        inbound:                inbound_params,
        outbound:               outbound_params,
        meta:                   meta_params,
        group_id:               group_id,
        group_email_address:    group_email_address,
        group_email_address_id: group_email_address_id,
        channel_id:             channel_id,
      }
    end

    let(:inbound_params) do
      {
        adapter: 'imap',
        options: {
          host:             'nonexisting.host.local',
          port:             993,
          ssl:              'ssl',
          user:             'some@example.com',
          password:         'xyz',
          ssl_verify:       true,
          archive:          true,
          archive_before:   '2025-01-01T00.00.000Z',
          archive_state_id: Ticket::State.find_by(name: 'open').id
        },
      }
    end
    let(:outbound_params) do
      {
        adapter: 'smtp',
        options: {
          host:                 'nonexisting.host.local',
          port:                 465,
          start_tls:            true,
          user:                 'some@example.com',
          password:             'xyz',
          ssl_verify:           true,
          ssl:                  true,
          domain:               'example.com',
          enable_starttls_auto: true,
        },
      }
    end
    let(:meta_params) do
      {
        realname: 'Testing',
        email:    'some@example.com',
        password: 'xyz',
      }
    end
    let(:group_id)               { nil }
    let(:group_email_address)    { false }
    let(:group_email_address_id) { nil }
    let(:channel_id)             { nil }

    before do
      Channel.where(area: 'Email::Account').each(&:destroy)

      allow(EmailHelper::Verify).to receive(:email).and_return({ result: 'ok' })
    end

    it 'creates new channel' do
      post '/api/v1/channels_email_verify', params: params
      expect(response).to have_http_status(:ok)

      expect(Channel.last).to have_attributes(
        group_id: Group.first.id,
        options:  include(
          inbound: include(
            options: include(
              archive:          'true',
              archive_before:   '2025-01-01T00.00.000Z',
              archive_state_id: Ticket::State.find_by(name: 'open').id.to_s,
            )
          )
        )
      )
    end

    context 'with a channel of another type' do
      let(:channel)    { create(:channel, area: 'Microsoft365::Account', options: { inbound: { adapter: 'imap', options: { password: 'stored_token' } }, outbound: { adapter: 'smtp', options: { password: 'stored_token' } } }) }
      let(:channel_id) { channel.id }

      it 'does not update the channel' do
        post '/api/v1/channels_email_verify', params: params
        expect(response).to have_http_status(:not_found)
        expect(channel.reload.options[:inbound][:options][:password]).to eq('stored_token')
        expect(channel.reload.options[:outbound][:options][:password]).to eq('stored_token')
      end
    end

    context 'when group email address handling is used' do
      let(:group) { create(:group, email_address: nil) }
      let(:group_id) { group.id }

      context 'when group email address should be set' do
        let(:group_email_address) { true }

        it 'creates new channel' do
          post '/api/v1/channels_email_verify', params: params
          expect(response).to have_http_status(:ok)

          expect(Channel.last.group.email_address_id).to eq(EmailAddress.find_by(channel_id: Channel.last.id).id)
        end
      end

      context 'when group email address should not be set' do
        let(:group_email_address) { false }

        it 'creates new channel' do
          post '/api/v1/channels_email_verify', params: params
          expect(response).to have_http_status(:ok)

          expect(Channel.last.group.email_address_id).to be_nil
        end
      end

      context 'when channel is already created' do
        let(:channel) do
          create(:email_channel).tap do |c|
            c.options['inbound']['options']['password'] = 'stored_password'
            c.options['outbound']['options'] ||= {}
            c.options['outbound']['options']['password'] = 'stored_password'
            c.save!
          end
        end
        let(:channel_id)          { channel.id }
        let!(:email_address)      { create(:email_address, channel: channel) }
        let(:group_email_address) { true }

        context 'without masked passwords' do
          let(:update_params) do
            params.deep_merge(
              inbound:  { options: { password: 'updated_password' } },
              outbound: { options: { password: 'updated_password' } },
            )
          end

          it 'updates channel' do
            post '/api/v1/channels_email_verify', params: update_params
            expect(response).to have_http_status(:ok)

            expect(channel.reload.group.email_address_id).to eq(email_address.id)
            expect(channel.reload.options[:inbound][:options][:password]).to eq('updated_password')
            expect(channel.reload.options[:outbound][:options][:password]).to eq('updated_password')
          end
        end

        context 'with masked passwords' do
          let(:update_params) do
            params.deep_merge(
              inbound:  { options: { password: SensitiveParamsHelper::SENSITIVE_MASK } },
              outbound: { options: { password: SensitiveParamsHelper::SENSITIVE_MASK } },
            )
          end

          it 'updates channel' do
            post '/api/v1/channels_email_verify', params: update_params
            expect(response).to have_http_status(:ok)

            expect(channel.reload.group.email_address_id).to eq(email_address.id)
            expect(channel.reload.options[:inbound][:options][:password]).to eq('stored_password')
            expect(channel.reload.options[:outbound][:options][:password]).to eq('stored_password')
          end
        end
      end
    end
  end

  describe 'POST /api/v1/channels_email_inbound', aggregate_failures: true, authenticated_as: :admin do
    let(:params) do
      {
        adapter: 'imap',
        options: {
          host:             'nonexisting.host.local',
          port:             993,
          ssl:              'ssl',
          user:             'some@example.com',
          password:         'xyz',
          ssl_verify:       true,
          archive:          true,
          archive_before:   '2025-01-01T00.00.000Z',
          archive_state_id: Ticket::State.find_by(name: 'open').id
        },
      }
    end
    let(:channel_id) { nil }

    before do
      allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok' })
    end

    context 'when creating new inbound configuration' do
      it 'tests inbound connection' do
        post '/api/v1/channels_email_inbound', params: params
        expect(response).to have_http_status(:ok)
        expect(json_response).to include('result' => 'ok')
      end
    end

    context 'with a channel of another type' do
      let(:channel) { create(:channel, area: 'Microsoft365::Account', options: { inbound: { adapter: 'imap', options: { password: 'stored_token' } } }) }
      let(:update_params) do
        params.merge(
          channel_id: channel.id,
          options:    params[:options].merge(password: SensitiveParamsHelper::SENSITIVE_MASK)
        )
      end

      it 'does not use the stored password for testing' do
        post '/api/v1/channels_email_inbound', params: update_params
        expect(response).to have_http_status(:ok)
        expect(EmailHelper::Probe).to have_received(:inbound).with(
          hash_including(
            options: hash_including(password: nil)
          )
        )
      end
    end

    context 'when updating existing channel' do
      let(:channel) do
        create(:email_channel).tap do |c|
          c.options['inbound']['options']['password'] = 'stored_password'
          c.save!
        end
      end
      let(:channel_id) { channel.id }

      context 'with new password' do
        let(:update_params) do
          params.merge(
            channel_id: channel_id,
            options:    params[:options].merge(password: 'new_password')
          )
        end

        it 'uses new password for testing' do
          allow(EmailHelper::Probe).to receive(:inbound).with(
            hash_including(
              options: hash_including(password: 'new_password')
            )
          ).and_return({ result: 'ok' })

          post '/api/v1/channels_email_inbound', params: update_params
          expect(response).to have_http_status(:ok)
          expect(EmailHelper::Probe).to have_received(:inbound).with(
            hash_including(
              options: hash_including(password: 'new_password')
            )
          )
        end
      end

      context 'with masked password' do
        let(:update_params) do
          params.merge(
            channel_id: channel_id,
            options:    params[:options].merge(password: SensitiveParamsHelper::SENSITIVE_MASK)
          )
        end

        it 'uses stored password for testing' do
          allow(EmailHelper::Probe).to receive(:inbound).with(
            hash_including(
              options: hash_including(password: 'stored_password')
            )
          ).and_return({ result: 'ok' })

          post '/api/v1/channels_email_inbound', params: update_params
          expect(response).to have_http_status(:ok)
          expect(EmailHelper::Probe).to have_received(:inbound).with(
            hash_including(
              options: hash_including(password: 'stored_password')
            )
          )
        end
      end

      context 'when response contains sensitive data' do
        before do
          allow(EmailHelper::Probe).to receive(:inbound).and_return(
            {
              result:   'ok',
              settings: {
                adapter: 'imap',
                options: {
                  password: 'sensitive_password',
                  host:     'test.example.com',
                  port:     993
                }
              }
            }
          )
        end

        it 'masks password in response' do
          post '/api/v1/channels_email_inbound', params: params
          expect(response).to have_http_status(:ok)
          expect(json_response).to include('result' => 'ok')
          # Password should be masked
          expect(json_response.dig('settings', 'options', 'password')).to eq(SensitiveParamsHelper::SENSITIVE_MASK)
        end
      end
    end
  end

  describe 'POST /api/v1/channels_email_outbound', aggregate_failures: true, authenticated_as: :admin do
    let(:params) do
      {
        adapter: 'smtp',
        options: {
          host:                 'nonexisting.host.local',
          port:                 465,
          start_tls:            true,
          user:                 'some@example.com',
          password:             'xyz',
          ssl_verify:           true,
          ssl:                  true,
          domain:               'example.com',
          enable_starttls_auto: true,
        },
      }
    end
    let(:email)      { 'test@example.com' }
    let(:channel_id) { nil }

    before do
      allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })
    end

    context 'when creating new outbound configuration' do
      it 'tests outbound connection' do
        post '/api/v1/channels_email_outbound', params: params.merge(email: email)
        expect(response).to have_http_status(:ok)
        expect(json_response).to include('result' => 'ok')
      end
    end

    context 'with a channel of another type' do
      let(:channel) { create(:channel, area: 'Microsoft365::Account', options: { outbound: { adapter: 'smtp', options: { password: 'stored_token' } } }) }
      let(:update_params) do
        params.merge(
          channel_id: channel.id,
          email:      email,
          options:    params[:options].merge(password: SensitiveParamsHelper::SENSITIVE_MASK)
        )
      end

      it 'does not use the stored password for testing' do
        post '/api/v1/channels_email_outbound', params: update_params
        expect(response).to have_http_status(:ok)
        expect(EmailHelper::Probe).to have_received(:outbound).with(
          hash_including(
            options: hash_including(password: nil)
          ),
          email
        )
      end
    end

    context 'when updating existing channel' do
      let(:channel) do
        create(:email_channel).tap do |c|
          c.options['outbound'] ||= {}
          c.options['outbound']['options'] ||= {}
          c.options['outbound']['options']['password'] = 'stored_password'
          c.save!
        end
      end
      let(:channel_id) { channel.id }

      context 'with new password' do
        let(:update_params) do
          params.merge(
            channel_id: channel_id,
            email:      email,
            options:    params[:options].merge(password: 'new_password')
          )
        end

        it 'uses new password for testing' do
          allow(EmailHelper::Probe).to receive(:outbound).with(
            hash_including(
              options: hash_including(password: 'new_password')
            ),
            email
          ).and_return({ result: 'ok' })

          post '/api/v1/channels_email_outbound', params: update_params
          expect(response).to have_http_status(:ok)
          expect(EmailHelper::Probe).to have_received(:outbound).with(
            hash_including(
              options: hash_including(password: 'new_password')
            ),
            email
          )
        end
      end

      context 'with masked password' do
        let(:update_params) do
          params.merge(
            channel_id: channel_id,
            email:      email,
            options:    params[:options].merge(password: SensitiveParamsHelper::SENSITIVE_MASK)
          )
        end

        it 'uses stored password for testing' do
          allow(EmailHelper::Probe).to receive(:outbound).with(
            hash_including(
              options: hash_including(password: 'stored_password')
            ),
            email
          ).and_return({ result: 'ok' })

          post '/api/v1/channels_email_outbound', params: update_params
          expect(response).to have_http_status(:ok)
          expect(EmailHelper::Probe).to have_received(:outbound).with(
            hash_including(
              options: hash_including(password: 'stored_password')
            ),
            email
          )
        end
      end

      context 'when response contains sensitive data' do
        before do
          allow(EmailHelper::Probe).to receive(:outbound).and_return(
            {
              result:   'ok',
              settings: {
                adapter: 'smtp',
                options: {
                  password: 'sensitive_password',
                  host:     'smtp.example.com',
                  port:     465
                }
              }
            }
          )
        end

        it 'masks password in response' do
          post '/api/v1/channels_email_outbound', params: params.merge(email: email)
          expect(response).to have_http_status(:ok)
          expect(json_response).to include('result' => 'ok')
          # Password should be masked
          expect(json_response.dig('settings', 'options', 'password')).to eq(SensitiveParamsHelper::SENSITIVE_MASK)
        end
      end
    end
  end

  describe 'POST /api/v1/channels_email_notification', aggregate_failures: true, authenticated_as: :user do
    let(:user) { create(:admin) }
    let(:params) do
      {
        adapter: 'smtp',
        options: {
          host:       'smtp.example.com',
          port:       587,
          user:       'some@example.com',
          password:   'xyz',
          ssl_verify: true,
        },
      }
    end

    let(:service_result) { { result: 'ok' } }
    let(:smtp_channel) do
      Channel.where(area: 'Email::Notification').to_a.find { it.options.dig(:outbound, :adapter) == 'smtp' }
    end

    context 'with the service stubbed' do
      before do
        allow(Service::System::CheckAndSetEmailNotificationConfiguration).to receive(:execute).and_return(service_result)
      end

      it 'checks and saves the configuration' do
        post '/api/v1/channels_email_notification', params: params, as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response).to eq('result' => 'ok')
        expect(Service::System::CheckAndSetEmailNotificationConfiguration).to have_received(:execute).with(
          adapter:           'smtp',
          new_configuration: include('host' => 'smtp.example.com', 'password' => 'xyz'),
          test_address:      nil,
        )
      end

      it 'passes the test address on' do
        post '/api/v1/channels_email_notification', params: params.merge(test_address: 'admin@example.com'), as: :json

        expect(Service::System::CheckAndSetEmailNotificationConfiguration).to have_received(:execute).with(
          include(test_address: 'admin@example.com'),
        )
      end

      context 'when the server refused the test mail' do
        let(:service_result) do
          {
            result:        'invalid',
            settings:      { adapter: 'smtp', options: { host: 'smtp.example.com', password: 'xyz' } },
            message:       'smtp.example.com: 554 5.7.1 Relay access denied',
            message_human: nil,
            invalid_field: {},
            refused:       true,
          }
        end

        it 'returns the refusal with the password masked' do
          post '/api/v1/channels_email_notification', params: params, as: :json

          expect(response).to have_http_status(:ok)
          expect(json_response).to include(
            'result'  => 'invalid',
            'refused' => true,
            'message' => 'smtp.example.com: 554 5.7.1 Relay access denied',
          )
          expect(json_response.dig('settings', 'options', 'password')).to eq(SensitiveParamsHelper::SENSITIVE_MASK)
        end
      end

      context 'with a masked password' do
        before do
          smtp_channel.options[:outbound][:options][:password] = 'stored_password'
          smtp_channel.save!
        end

        it 'uses the stored password' do
          post '/api/v1/channels_email_notification',
               params: params.deep_merge(options: { password: SensitiveParamsHelper::SENSITIVE_MASK }), as: :json

          expect(Service::System::CheckAndSetEmailNotificationConfiguration).to have_received(:execute).with(
            include(new_configuration: include('password' => 'stored_password')),
          )
        end

        context 'when a channel signed in at a provider sends over SMTP too' do
          before do
            create(:email_notification_channel, :google, active: false)

            # Behind the provider channel, so that a lookup by adapter alone meets that one first.
            smtp_channel.dup.save!
            smtp_channel.destroy!
          end

          it 'uses the stored password and not the token of that channel' do
            post '/api/v1/channels_email_notification',
                 params: params.deep_merge(options: { password: SensitiveParamsHelper::SENSITIVE_MASK }), as: :json

            expect(Service::System::CheckAndSetEmailNotificationConfiguration).to have_received(:execute).with(
              include(new_configuration: include('password' => 'stored_password')),
            )
          end
        end
      end

      context 'when user is not an admin' do
        let(:user) { create(:agent) }

        it 'is forbidden' do
          post '/api/v1/channels_email_notification', params: params, as: :json

          expect(response).to have_http_status(:forbidden)
          expect(Service::System::CheckAndSetEmailNotificationConfiguration).not_to have_received(:execute)
        end
      end

      context 'when the system is a hosted one' do
        before { Setting.set('system_online_service', true) }

        it 'is forbidden' do
          post '/api/v1/channels_email_notification', params: params, as: :json

          expect(response).to have_http_status(:forbidden)
          expect(Service::System::CheckAndSetEmailNotificationConfiguration).not_to have_received(:execute)
        end
      end
    end

    context 'when the request claims the sender to be internal-only' do
      before do
        allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })
      end

      it 'saves the sender as not internal-only' do
        post '/api/v1/channels_email_notification',
             params: params.merge(internal_only: true).deep_merge(options: { internal_only: true }), as: :json

        expect(response).to have_http_status(:ok)
        expect(smtp_channel.reload).to have_attributes(
          active:  true,
          options: include(outbound: include(internal_only: false)),
        )
      end
    end
  end

  describe 'GET /api/v1/channels_email_notification', aggregate_failures: true, authenticated_as: :user do
    let(:user)             { create(:admin) }
    let(:notification_ids) { Channel.in_area('Email::Notification').reorder(:id).ids }

    before { create(:email_notification_channel, :google, active: false) }

    it 'lists the notification channels and the sender' do
      get '/api/v1/channels_email_notification', as: :json

      expect(response).to have_http_status(:ok)
      expect(json_response).to include(
        'notification_channel_ids' => notification_ids,
        'config'                   => { 'notification_sender' => Setting.get('notification_sender') },
      )
      expect(json_response.dig('assets', 'Channel').keys).to match_array(notification_ids.map(&:to_s))
    end

    it 'leaves the tokens of a signed-in channel out' do
      get '/api/v1/channels_email_notification', as: :json

      auth = json_response.dig('assets', 'Channel').values.filter_map { it.dig('options', 'auth') }.sole
      expect(auth.values).not_to include('access_token', 'refresh_token', 'id_token', 'client_secret')
    end

    context 'with only the permission of the Google channel' do
      let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.channel_google'])]) }

      it 'may load the notification channels' do
        get '/api/v1/channels_email_notification', as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response).to include('notification_channel_ids' => notification_ids)
      end

      it 'may not set up SMTP or Sendmail' do
        allow(Service::System::CheckAndSetEmailNotificationConfiguration).to receive(:execute).and_return({ result: 'ok' })

        post '/api/v1/channels_email_notification',
             params: { adapter: 'smtp', options: { host: 'smtp.example.com', password: SensitiveParamsHelper::SENSITIVE_MASK } }, as: :json

        expect(response).to have_http_status(:forbidden)
        expect(Service::System::CheckAndSetEmailNotificationConfiguration).not_to have_received(:execute)
      end

      it 'may not read the email accounts' do
        get '/api/v1/channels_email', as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end

    context 'with the permission of another channel' do
      let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.channel_sms'])]) }

      it 'is forbidden' do
        get '/api/v1/channels_email_notification', as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end

    context 'when user is not an admin' do
      let(:user) { create(:agent) }

      it 'is forbidden' do
        get '/api/v1/channels_email_notification', as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end

    context 'when the system is a hosted one' do
      before { Setting.set('system_online_service', true) }

      it 'is forbidden' do
        get '/api/v1/channels_email_notification', as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end
  end
end
