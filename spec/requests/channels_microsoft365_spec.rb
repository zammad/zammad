# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Microsoft365 channel API endpoints', type: :request do
  let(:admin)                 { create(:admin) }
  let!(:microsoft365_channel) { create(:microsoft365_channel) }

  describe 'DELETE /api/v1/channels_microsoft365', authenticated_as: :admin do
    context 'without a email address relation' do
      let(:params) do
        {
          id: microsoft365_channel.id
        }
      end

      it 'responds 200 OK' do
        delete '/api/v1/channels_microsoft365', params: params, as: :json

        expect(response).to have_http_status(:ok)
      end

      it 'microsoft365 channel deleted' do
        expect { delete '/api/v1/channels_microsoft365', params: params, as: :json }.to change(Channel, :count).by(-1)
      end
    end

    context 'with a email address relation' do
      let(:params) do
        {
          id: microsoft365_channel.id
        }
      end

      before do
        create(:email_address, channel: microsoft365_channel)
      end

      it 'responds 200 OK' do
        delete '/api/v1/channels_microsoft365', params: params, as: :json

        expect(response).to have_http_status(:ok)
      end

      it 'microsoft365 channel and related email address deleted' do
        expect { delete '/api/v1/channels_microsoft365', params: params, as: :json }.to change(Channel, :count).by(-1).and change(EmailAddress, :count).by(-1)
      end
    end
  end

  describe 'POST /api/v1/channels_microsoft365/inbound/ID' do
    let(:channel) { create(:microsoft365_channel) }
    let(:group)   { create(:group) }

    before do
      Channel.where(area: 'Microsoft365::Account').each(&:destroy)
      allow_any_instance_of(Channel).to receive(:refresh_xoauth2!).and_return(true)
      allow(EmailHelper::Probe).to receive(:inbound).and_return({ result: 'ok' })
    end

    it 'does not update inbound options of the channel' do
      expect do
        post "/api/v1/channels_microsoft365/inbound/#{channel.id}", params: { group_id: group.id, options: { folder: 'SomeFolder', keep_on_server: 'true' } }
      end.not_to change(channel, :updated_at)
    end
  end

  describe 'POST /api/v1/channels_microsoft365/verify/ID', aggregate_failures: true, authenticated_as: :admin do
    let(:channel) { create(:microsoft365_channel) }
    let(:group)         { create(:group, email_address_id: nil) }
    let(:email_address) { create(:email_address, channel: channel) }

    before do
      Channel.where(area: 'Microsoft365::Account').each(&:destroy)

      email_address
    end

    it 'updates inbound options of the channel' do
      post "/api/v1/channels_microsoft365_verify/#{channel.id}", params: { group_id: group.id, options: { folder: 'SomeFolder', keep_on_server: 'true', archive: 'true', archive_before: '2025-01-01T00.00.000Z', archive_state_id: Ticket::State.find_by(name: 'open').id } }
      expect(response).to have_http_status(:ok)

      channel.reload

      expect(channel).to have_attributes(
        group_id: group.id,
        options:  include(
          inbound: include(
            options: include(
              folder:           'SomeFolder',
              keep_on_server:   'true',
              archive:          'true',
              archive_before:   '2025-01-01T00.00.000Z',
              archive_state_id: Ticket::State.find_by(name: 'open').id.to_s,
            )
          )
        )
      )
    end

    context 'when group email address is used' do
      it 'updates the group email address' do
        post "/api/v1/channels_microsoft365_verify/#{channel.id}", params: { group_email_address: true, group_id: group.id, options: { folder_id: 'AAMkAD=', keep_on_server: 'true' } }

        expect(response).to have_http_status(:ok)
        expect(channel.group.reload.email_address_id).to eq(email_address.id)
      end

      context 'when group email should not be changed' do
        it 'does not update the group email address' do
          post "/api/v1/channels_microsoft365_verify/#{channel.id}", params: { group_email_address: false, group_id: group.id, options: { folder_id: 'AAMkAD=', keep_on_server: 'true' } }

          expect(response).to have_http_status(:ok)
          expect(channel.reload.group.email_address_id).to be_nil
        end
      end

      context 'when group email should be changed to specific email address' do
        let(:email_address2) { create(:email_address, channel: channel) }

        it 'updates the group email address' do
          post "/api/v1/channels_microsoft365_verify/#{channel.id}", params: { group_email_address: true, group_email_address_id: email_address2.id, group_id: group.id, options: { folder_id: 'AAMkAD=', keep_on_server: 'true' } }

          expect(response).to have_http_status(:ok)
          expect(channel.reload.group.email_address_id).to eq(email_address2.id)
        end
      end
    end
  end

  describe 'POST /api/v1/channels_microsoft365_notification_hve', aggregate_failures: true, authenticated_as: :user do
    let(:user)   { admin }
    let(:params) { { address: 'hve@example.com', test_address: 'agent@example.com' } }
    let(:auth)   { { provider: 'microsoft365_hve', type: 'XOAUTH2', access_token: 'hve_token', expires_in: 3599, created_at: Time.zone.now } }

    before do
      allow(ExternalCredential::Microsoft365HVE).to receive(:request_token).and_return(auth)
      allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })
    end

    it 'connects the HVE account for notification delivery' do
      post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

      expect(response).to have_http_status(:ok)

      channel = Channel.find(json_response['notification_channel_id'])
      expect(channel).to have_attributes(area: 'Email::Notification', active: true)
      expect(channel.options[:outbound]).to include(internal_only: true, options: include(host: 'smtp.hve.mx.microsoft', user: 'hve@example.com'))
      expect(EmailHelper::Probe).to have_received(:outbound).with(anything, Setting.get('notification_sender'), system_bcc: false, recipient: 'agent@example.com')
    end

    context 'with an invalid HVE address' do
      let(:params) { { address: 'hve', test_address: 'agent@example.com' } }

      it 'refuses without a token request' do
        post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(ExternalCredential::Microsoft365HVE).not_to have_received(:request_token)
      end
    end

    context 'when Microsoft refuses the token' do
      before { allow(ExternalCredential::Microsoft365HVE).to receive(:request_token).and_raise(Exceptions::UnprocessableContent, 'AADSTS7000215: Invalid client secret provided.') }

      it 'leaves the current delivery in place' do
        active_ids = Channel.in_area('Email::Notification').where(active: true).ids

        expect { post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json }.not_to change(Channel, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('AADSTS7000215: Invalid client secret provided.')
        expect(Channel.in_area('Email::Notification').where(active: true).ids).to eq(active_ids)
        expect(EmailHelper::Probe).not_to have_received(:outbound)
      end
    end

    context 'when the HVE server refuses the test mail' do
      before { allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'invalid', message: '550 5.7.244', message_human: 'Delivery refused.' }) }

      it 'leaves the current delivery in place' do
        active_ids = Channel.in_area('Email::Notification').where(active: true).ids

        post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to start_with('Delivery refused.')
        expect(Channel.in_area('Email::Notification').where(active: true).ids).to eq(active_ids)
      end
    end

    context 'with only the permission of the Email channel' do
      let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.channel_email'])]) }

      it 'is forbidden' do
        post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end

    context 'with only the permission of the Microsoft 365 channel' do
      let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.channel_microsoft365'])]) }

      it 'connects' do
        post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    context 'when the system is a hosted one' do
      before { Setting.set('system_online_service', true) }

      it 'is forbidden' do
        post '/api/v1/channels_microsoft365_notification_hve', params:, as: :json

        expect(response).to have_http_status(:forbidden)
      end
    end
  end
end
