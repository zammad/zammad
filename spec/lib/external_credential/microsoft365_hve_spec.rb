# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ExternalCredential::Microsoft365HVE do
  let(:address)       { 'hve@example.com' }
  let(:client_tenant) { nil }
  let(:token_url)     { "https://login.microsoftonline.com/#{client_tenant || 'example.com'}/oauth2/v2.0/token" }
  let(:token_body)    { { token_type: 'Bearer', expires_in: 3599, access_token: 'hve_token' }.to_json }

  before do
    create(:external_credential, name: 'microsoft365', credentials: { client_id: 'client_id', client_secret: 'client_secret', client_tenant: client_tenant }.compact)
    stub_request(:post, token_url).to_return(status: 200, body: token_body)
  end

  describe '.request_token' do
    it 'requests an app-only token for SMTP', :aggregate_failures do
      result = described_class.request_token(address)

      expect(result).to include(provider: 'microsoft365_hve', type: 'XOAUTH2', client_tenant: 'example.com', access_token: 'hve_token')
      expect(result).not_to include(:client_secret, :refresh_token)
      expect(a_request(:post, token_url).with(body: {
                                                client_id:     'client_id',
                                                client_secret: 'client_secret',
                                                scope:         'https://outlook.office.com/.default',
                                                grant_type:    'client_credentials',
                                              })).to have_been_made
    end

    context 'with the tenant of the app' do
      let(:client_tenant) { 'contoso.onmicrosoft.com' }

      it 'requests the token from that tenant' do
        expect(described_class.request_token(address)).to include(client_tenant: 'contoso.onmicrosoft.com')
      end
    end

    context 'with a multi-tenant authority as the tenant of the app' do
      let(:client_tenant) { 'common' }
      let(:token_url)     { 'https://login.microsoftonline.com/example.com/oauth2/v2.0/token' }

      it 'requests the token from the tenant of the HVE address' do
        expect(described_class.request_token(address)).to include(client_tenant: 'example.com')
      end
    end

    context 'when Microsoft refuses the app' do
      let(:token_body) { { error: 'unauthorized_client', error_description: 'AADSTS700016: Application not found.' }.to_json }

      before { stub_request(:post, token_url).to_return(status: 400, body: token_body) }

      it 'raises the reason' do
        expect { described_class.request_token(address) }.to raise_error(Exceptions::UnprocessableContent, 'AADSTS700016: Application not found.')
      end
    end

    context 'without the Microsoft 365 app' do
      before { ExternalCredential.destroy_all }

      it 'raises' do
        expect { described_class.request_token(address) }.to raise_error(Exceptions::UnprocessableContent, 'No Microsoft 365 app configured!')
      end
    end
  end

  describe '.refresh_token' do
    let(:token)      { { provider: 'microsoft365_hve', type: 'XOAUTH2', client_tenant: 'example.com', access_token: 'old_token', expires_in:, created_at: } }
    let(:expires_in) { 3599 }

    context 'with a fresh token' do
      let(:created_at) { 10.minutes.ago }

      it 'keeps it' do
        expect(described_class.refresh_token(token)).to eq(token)
      end
    end

    context 'with an expiring token' do
      let(:created_at) { 56.minutes.ago }

      it 'requests a new one with the current secret of the app', :aggregate_failures do
        ExternalCredential.find_by(name: 'microsoft365').update!(credentials: { client_id: 'client_id', client_secret: 'new_secret' })

        expect(described_class.refresh_token(token)).to include(access_token: 'hve_token', created_at: be > 1.minute.ago)
        expect(a_request(:post, token_url).with(body: hash_including(client_secret: 'new_secret', grant_type: 'client_credentials'))).to have_been_made
      end
    end

    context 'with a tenant that shortens the lifetime of its tokens' do
      let(:expires_in) { 599 }

      context 'with a token that is still valid' do
        let(:created_at) { 4.minutes.ago }

        it 'keeps it' do
          expect(described_class.refresh_token(token)).to eq(token)
        end
      end

      context 'with a token that expires before the default lifetime ends' do
        let(:created_at) { 6.minutes.ago }

        it 'requests a new one' do
          expect(described_class.refresh_token(token)).to include(access_token: 'hve_token', expires_in: 3599)
        end
      end
    end

    context 'with a token of unknown lifetime' do
      let(:expires_in) { nil }
      let(:created_at) { 1.minute.ago }

      it 'requests a new one' do
        expect(described_class.refresh_token(token)).to include(access_token: 'hve_token', expires_in: 3599)
      end
    end
  end

  describe '.channel_options_outbound' do
    it 'sends over the HVE server to internal recipients only' do
      expect(described_class.channel_options_outbound(address)).to include(
        adapter:       'smtp',
        options:       include(host: 'smtp.hve.mx.microsoft', port: 587, user: address, authentication: 'xoauth2'),
        internal_only: true,
      )
    end
  end

  describe '.link_account' do
    it 'has no browser sign-in' do
      expect { ExternalCredential.link_account('microsoft365_hve', 'token', {}) }.to raise_error(Exceptions::UnprocessableContent)
    end
  end

  describe 'Channel#deliver' do
    let(:channel) do
      create(:email_notification_channel, options: {
               outbound: described_class.channel_options_outbound(address).deep_merge(options: { password: 'old_token' }),
               auth:     { provider: 'microsoft365_hve', type: 'XOAUTH2', client_tenant: 'example.com', access_token: 'old_token', created_at: 2.hours.ago },
             })
    end
    let(:driver) { instance_double(Channel::Driver::Smtp, deliver: true) }

    before { allow(Channel::Driver::Smtp).to receive(:new).and_return(driver) }

    it 'sends with a new token' do
      channel.deliver({}, true)

      expect(driver).to have_received(:deliver).with(include('password' => 'hve_token', 'user' => address), {}, true)
    end
  end
end
