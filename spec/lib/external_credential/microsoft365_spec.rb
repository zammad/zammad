# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ExternalCredential::Microsoft365 do

  let(:token_url)                 { 'https://login.microsoftonline.com/common/oauth2/v2.0/token' }
  let(:token_url_with_tenant)     { 'https://login.microsoftonline.com/tenant/oauth2/v2.0/token' }
  let(:authorize_url)             { "https://login.microsoftonline.com/common/oauth2/v2.0/authorize?access_type=offline&client_id=#{client_id}&prompt=login&redirect_uri=http%3A%2F%2Fzammad.example.com%2Fapi%2Fv1%2Fexternal_credentials%2Fmicrosoft365%2Fcallback&response_type=code&scope=https%3A%2F%2Foutlook.office.com%2FIMAP.AccessAsUser.All+https%3A%2F%2Foutlook.office.com%2FSMTP.Send+offline_access+openid+profile+email" }
  let(:authorize_url_with_tenant) { "https://login.microsoftonline.com/tenant/oauth2/v2.0/authorize?access_type=offline&client_id=#{client_id}&prompt=login&redirect_uri=http%3A%2F%2Fzammad.example.com%2Fapi%2Fv1%2Fexternal_credentials%2Fmicrosoft365%2Fcallback&response_type=code&scope=https%3A%2F%2Foutlook.office.com%2FIMAP.AccessAsUser.All+https%3A%2F%2Foutlook.office.com%2FSMTP.Send+offline_access+openid+profile+email" }

  let(:id_token) { 'eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiIsImtpZCI6ImtnMkxZczJUMENUaklmajRydDZKSXluZW4zOCJ9.eyJhdWQiOiIyMTk4NTFhYS0wMDAwLTRhNDctMTExMS0zMmQwNzAyZTAxMjM0IiwiaXNzIjoiaHR0cHM6Ly9sb2dpbi5taWNyb3NvZnRvbmxpbmUuY29tLzM2YTlhYjU1LWZpZmEtMjAyMC04YTc4LTkwcnM0NTRkYmNmZDJkL3YyLjAiLCJpYXQiOjEzMDE1NTE4MzUsIm5iZiI6MTMwMTU1MTgzNSwiZXhwIjoxNjAxNTU5NzQ0LCJuYW1lIjoiRXhhbXBsZSBVc2VyIiwib2lkIjoiMTExYWIyMTQtMTJzNy00M2NnLThiMTItM2ozM2UydDBjYXUyIiwicHJlZmVycmVkX3VzZXJuYW1lIjoidGVzdEBleGFtcGxlLmNvbSIsImVtYWlsIjoidGVzdEBleGFtcGxlLmNvbSIsInJoIjoiMC40MjM0LWZmZnNmZGdkaGRLZUpEU1hiejlMYXBSbUNHZGdmZ2RmZ0kwZHkwSEF1QlhaSEFNYy4iLCJzdWIiOiJYY0VlcmVyQkVnX0EzNWJlc2ZkczNMTElXNjU1NFQtUy0ycGRnZ2R1Z3c1NDNXT2xJIiwidGlkIjoiMzZhOWFiNTUtZmlmYS0yMDIwLThhNzgtOTByczQ1NGRiY2ZkMmQiLCJ1dGkiOiJEU0dGZ3Nhc2RkZmdqdGpyMzV3cWVlIiwidmVyIjoiMi4wIn0=.l0nglq4rIlkR29DFK3PQFQTjE-VeHdgLmcnXwGvT8Z-QBaQjeTAcoMrVpr0WdL6SRYiyn2YuqPnxey6N0IQdlmvTMBv0X_dng_y4CiQ8ABdZrQK0VSRWZViboJgW5iBvJYFcMmVoilHChueCzTBnS1Wp2KhirS2ymUkPHS6AB98K0tzOEYciR2eJsJ2JOdo-82oOW4w6tbbqMvzT3DzsxqPQRGe2hUbNqo6gcwJLqq4t0bNf5XiYThw1sv4IivERmqW_pfybXEseKyZGd4NnJ6WwwOgTz5tkoLwls_YeDZVcp_Fpw9XR7J0UlyPqLtoUEjVihdyrJjAbdtHFKdOjrw' }
  let(:access_token)  { '000.0000lvC3gAbjs8CYoKitfqM5LBS5N13374MCg6pNpZ28mxO2HuZvg0000_rsW00aACmFEto1BJeGDuu0000vmV6Esqv78iec-FbEe842ZevQtOOemQyQXjhMs62K1E6g3ehDLPRp6j4vtpSKSb6I-3MuDPfdzdqI23hM0' }
  let(:refresh_token) { '1//00000VO1ES0hFCgYIARAAGAkSNwF-L9IraWQNMj5ZTqhB00006DssAYcpEyFks5OuvZ1337wrqX0D7tE5o71FIPzcWEMM5000004' }
  let(:request_token) { 'test_oauth_state' }

  let(:scope_payload) { 'https://outlook.office.com/IMAP.AccessAsUser.All https://outlook.office.com/SMTP.Send offline_access openid profile email' }
  let(:scope_stub) { scope_payload }

  let(:client_id) { '123' }
  let(:client_secret)      { '345' }
  let(:client_tenant)      { 'tenant' }
  let(:authorization_code) { '567' }

  let(:email_address) { 'test@example.com' }
  let(:provider)  { 'microsoft365' }
  let(:token_ttl) { 3599 }

  let!(:token_response_payload) do
    {
      'access_token'  => access_token,
      'expires_in'    => token_ttl,
      'refresh_token' => refresh_token,
      'scope'         => scope_stub,
      'token_type'    => 'Bearer',
      'id_token'      => id_token,
      'type'          => 'XOAUTH2',
    }
  end

  describe '.link_account' do
    let!(:authorization_payload) do
      {
        code:       authorization_code,
        scope:      scope_payload,
        state:      request_token,
        authuser:   '4',
        hd:         'example.com',
        prompt:     'consent',
        controller: 'external_credentials',
        action:     'callback',
        provider:   provider
      }
    end

    before do
      # we check the TTL of tokens and therefore need freeze the time
      freeze_time
    end

    context 'success' do

      let(:request_payload) do
        {
          'client_secret' => client_secret,
          'code'          => authorization_code,
          'grant_type'    => 'authorization_code',
          'client_id'     => client_id,
          'redirect_uri'  => ExternalCredential.callback_url(provider),
        }
      end

      before do
        stub_request(:post, token_url)
          .with(body: hash_including(request_payload))
          .to_return(status: 200, body: token_response_payload.to_json, headers: {})

        create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
      end

      it 'creates a Channel instance', :aggregate_failures do
        channel = described_class.link_account(request_token, authorization_payload)

        expect(channel.options).to include(
          'inbound'  => include(
            'options' => include(
              'auth_type' => 'XOAUTH2',
              'host'      => 'outlook.office365.com',
              'ssl'       => 'ssl',
              'user'      => email_address,
            )
          ),
          'outbound' => include(
            'options' => include(
              'authentication' => 'xoauth2',
              'host'           => 'smtp.office365.com',
              'port'           => 587,
              'user'           => email_address,
            )
          ),
          'auth'     => include(
            'access_token'  => access_token,
            'expires_in'    => token_ttl,
            'refresh_token' => refresh_token,
            'scope'         => scope_stub,
            'token_type'    => 'Bearer',
            'id_token'      => id_token,
            'created_at'    => Time.zone.now,
            'type'          => 'XOAUTH2',
            'client_id'     => client_id,
            'client_secret' => client_secret,
          ),
        )

        channel.options[:inbound][:options][:keep_on_server] = true
        channel.save

        channel = described_class.link_account(request_token, authorization_payload.merge(channel_id: channel.id))
        expect(channel.reload.options[:inbound][:options][:keep_on_server]).to be(true)
      end

      context 'when users do not match', :aggregate_failures do
        let(:existing_channel) do
          ENV['MICROSOFT365_USER']          = 'zammad@outlook.com'
          ENV['MICROSOFT365_CLIENT_ID']     = 'xxx'
          ENV['MICROSOFT365_CLIENT_SECRET'] = 'xxx'
          ENV['MICROSOFT365_CLIENT_TENANT'] = 'xxx'

          create(:microsoft365_channel)
        end

        it 'generates a link to an error dialog & does not update the channel' do
          link_account_response = described_class.link_account(request_token, authorization_payload.merge(channel_id: existing_channel.id))

          expect(link_account_response).to eq("#{Setting.get('http_type')}://#{Setting.get('fqdn')}/#channels/microsoft365/error/user_mismatch/channel/#{existing_channel.id}")

          expect(existing_channel.reload.options.dig(:inbound, :options, :user)).to eq('zammad@outlook.com')
          expect(existing_channel.reload.options.dig(:outbound, :options, :user)).to eq('zammad@outlook.com')
        end
      end
    end

    context 'when running as an online service with a multi_tenant_app credential (PKCE)' do
      let(:code_verifier) { 'test_code_verifier' }

      let(:request_payload) do
        {
          'client_secret' => client_secret,
          'code'          => authorization_code,
          'grant_type'    => 'authorization_code',
          'client_id'     => client_id,
          'redirect_uri'  => ExternalCredential.callback_url(provider),
          'code_verifier' => code_verifier,
        }
      end

      before do
        Setting.set('system_online_service', true)

        stub_request(:post, token_url)
          .with(body: hash_including(request_payload))
          .to_return(status: 200, body: token_response_payload.to_json, headers: {})

        create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret, multi_tenant_app: true })
      end

      it 'forwards code_verifier to the token request' do
        channel = described_class.link_account(request_token, authorization_payload.merge(code_verifier: code_verifier))
        expect(channel).to be_a(Channel)
      end
    end

    context 'when signing in for notification delivery' do
      before do
        stub_request(:post, token_url).to_return(status: 200, body: token_response_payload.to_json, headers: {})
        allow(EmailHelper::Probe).to receive(:outbound).and_return({ result: 'ok' })

        create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
      end

      it 'creates the notification channel only', :aggregate_failures do
        channel = nil

        expect { channel = described_class.link_account(request_token, authorization_payload.merge(notification: true)) }
          .to not_change(Channel.in_area('Microsoft365::Account'), :count)
          .and not_change(EmailAddress, :count)

        expect(channel).to have_attributes(area: 'Email::Notification', active: true)
        expect(channel.options).to include(
          'outbound' => include(
            'adapter' => 'smtp',
            'options' => include('host' => 'smtp.office365.com', 'user' => email_address, 'authentication' => 'xoauth2', 'password' => access_token),
          ),
          'auth'     => include('provider' => provider, 'refresh_token' => refresh_token),
        )
        expect(channel.options[:outbound][:options]).not_to have_key(:shared_mailbox)
      end

      context 'with a shared mailbox' do
        let(:shared_mailbox) { 'shared@example.com' }

        it 'logs in as the delegate and sends from the shared mailbox', :aggregate_failures do
          channel = described_class.link_account(request_token, authorization_payload.merge(notification: true, shared_mailbox:))

          expect(channel.options[:outbound][:options]).to include(user: email_address, shared_mailbox:)
          expect(EmailHelper::Probe).to have_received(:outbound).with(include(options: include(shared_mailbox:)), anything, system_bcc: false, recipient: nil)
        end
      end
    end

    context 'when OAuth state is invalid' do
      it 'raises an error' do
        expect do
          described_class.link_account('wrong_state', authorization_payload)
        end.to raise_error(Exceptions::UnprocessableContent, 'Invalid OAuth state parameter.')
      end
    end

    context 'API errors' do

      let(:response_body) { response_payload&.to_json }

      before do
        stub_request(:post, token_url).to_return(status: response_status, body: response_body, headers: {})

        create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
      end

      shared_examples 'failed attempt' do
        it 'raises an exception' do
          expect do
            described_class.link_account(request_token, authorization_payload)
          end.to raise_error(Exceptions::UnprocessableContent, exception_message)
        end
      end

      context '404 invalid_client' do
        let(:response_status) { 404 }
        let(:response_payload) do
          {
            error:             'invalid_client',
            error_description: 'The OAuth client was not found.'
          }
        end
        let(:exception_message) { 'Request failed! ERROR: invalid_client ([withheld])' }

        include_examples 'failed attempt'
      end

      context '500 Internal Server Error' do
        let(:response_status)   { 500 }
        let(:response_payload)  { nil }
        let(:exception_message) { 'Request failed! (code: 500)' }

        include_examples 'failed attempt'
      end

      context '502 with the error page of a gateway' do
        let(:response_status)   { 502 }
        let(:response_body)     { '<html>Bad Gateway</html>' }
        let(:exception_message) { 'Request failed! (code: 502)' }

        include_examples 'failed attempt'
      end

      context '200 without an access token' do
        let(:response_status)   { 200 }
        let(:response_payload)  { token_response_payload.except('access_token') }
        let(:exception_message) { 'No access_token for authorization request found!' }

        include_examples 'failed attempt'
      end
    end
  end

  describe '.refresh_token' do
    let!(:authorization_payload) do
      {
        code:       authorization_code,
        scope:      scope_payload,
        state:      request_token,
        authuser:   '4',
        hd:         'example.com',
        prompt:     'consent',
        controller: 'external_credentials',
        action:     'callback',
        provider:   provider
      }
    end
    let!(:channel) do
      stub_request(:post, token_url).to_return(status: 200, body: token_response_payload.to_json, headers: {})

      create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
      channel = described_class.link_account(request_token, authorization_payload)

      # remove stubs and allow new stubbing for tested requests
      WebMock.reset!

      channel
    end

    before do
      # we check the TTL of tokens and therefore need freeze the time
      freeze_time
    end

    context 'success' do

      let!(:expired_at) { channel.options['auth']['created_at'] }

      before do
        stub_request(:post, token_url).to_return(status: 200, body: response_payload.to_json, headers: {})
      end

      context 'access_token still valid' do
        let(:response_payload) do
          {
            'access_token' => access_token,
            'expires_in'   => token_ttl,
            'scope'        => scope_stub,
            'token_type'   => 'Bearer',
            'type'         => 'XOAUTH2',
          }
        end

        it 'does not refresh' do
          expect do
            channel.refresh_xoauth2!
          end.not_to change { channel.options['auth']['created_at'] }
        end
      end

      context 'access_token expired' do
        let(:refreshed_access_token) { 'some_new_token' }

        let(:response_payload) do
          {
            'access_token' => refreshed_access_token,
            'expires_in'   => token_ttl,
            'scope'        => scope_stub,
            'token_type'   => 'Bearer',
            'type'         => 'XOAUTH2',
          }
        end

        before do
          travel 1.hour
        end

        it 'refreshes token' do
          expect do
            channel.refresh_xoauth2!
          end.to change { channel.options['auth'] }.to include(
            'created_at'   => Time.zone.now,
            'access_token' => refreshed_access_token,
          )
        end
      end
    end

    context 'API errors' do

      before do
        stub_request(:post, token_url).to_return(status: response_status, body: response_payload&.to_json, headers: {})

        # invalidate existing token
        travel 1.hour
      end

      shared_examples 'failed attempt' do
        it 'raises an exception' do
          expect do
            channel.refresh_xoauth2!
          end.to raise_error(RuntimeError, exception_message)
        end
      end

      context '400 invalid_client' do
        let(:response_status) { 400 }
        let(:response_payload) do
          {
            error:             'invalid_client',
            error_description: 'The OAuth client was not found.'
          }
        end
        let(:exception_message) { %r{ERROR: invalid_client} }

        include_examples 'failed attempt'

        it 'keeps the stored tokens', :aggregate_failures do
          expect { channel.refresh_xoauth2! }.to raise_error(Channel::XOAuth2RefreshError)
          expect(channel.reload.options['auth']).to include('access_token' => access_token, 'refresh_token' => refresh_token)
        end
      end

      context '500 Internal Server Error' do
        let(:response_status) { 500 }
        let(:response_payload)  { nil }
        let(:exception_message) { %r{code: 500} }

        include_examples 'failed attempt'
      end
    end
  end

  describe '.request_account_to_link' do
    let(:state) { 'test_oauth_state' }

    before { allow(SecureRandom).to receive(:urlsafe_base64).and_return(state) }

    it 'generates authorize_url and state from credentials', :aggregate_failures do
      microsoft365 = create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
      request      = described_class.request_account_to_link(microsoft365.credentials)

      expect(request[:authorize_url]).to eq("#{authorize_url}&state=#{state}")
      expect(request[:request_token]).to eq(state)
      expect(request).not_to have_key(:code_verifier)
    end

    context 'when signing in for notification delivery' do
      it 'asks for the scopes of sending only' do
        microsoft365 = create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret })
        request      = described_class.request_account_to_link(microsoft365.credentials.merge(notification: true))

        expect(Rack::Utils.parse_query(URI(request[:authorize_url]).query)['scope'])
          .to eq('https://outlook.office.com/SMTP.Send offline_access openid profile')
      end
    end

    context 'when running as an online service with a multi_tenant_app credential (PKCE)' do
      let(:verifier)             { 'test_code_verifier' }
      let(:expected_challenge)   { Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false) }
      let(:authorize_url_pkce)   { "https://login.microsoftonline.com/common/oauth2/v2.0/authorize?access_type=offline&client_id=#{client_id}&code_challenge=#{expected_challenge}&code_challenge_method=S256&prompt=login&redirect_uri=http%3A%2F%2Fzammad.example.com%2Fapi%2Fv1%2Fexternal_credentials%2Fmicrosoft365%2Fcallback&response_type=code&scope=https%3A%2F%2Foutlook.office.com%2FIMAP.AccessAsUser.All+https%3A%2F%2Foutlook.office.com%2FSMTP.Send+offline_access+openid+profile+email&state=#{state}" }

      before do
        Setting.set('system_online_service', true)
        allow(described_class).to receive(:generate_code_verifier).and_return(verifier)
      end

      it 'returns code_verifier and adds code_challenge with S256 method to the URL', :aggregate_failures do
        microsoft365 = create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret, multi_tenant_app: true })
        request      = described_class.request_account_to_link(microsoft365.credentials)

        expect(request[:authorize_url]).to eq(authorize_url_pkce)
        expect(request[:request_token]).to eq(state)
        expect(request[:code_verifier]).to eq(verifier)
      end

      it 'does not enable PKCE when multi_tenant_app is false' do
        microsoft365 = create(:external_credential, name: provider, credentials: { client_id: client_id, client_secret: client_secret, multi_tenant_app: false })
        request      = described_class.request_account_to_link(microsoft365.credentials)

        expect(request).not_to have_key(:code_verifier)
      end
    end

    context 'errors' do

      shared_examples 'failed attempt' do
        it 'raises an exception' do
          expect do
            described_class.request_account_to_link(credentials, app_required)
          end.to raise_error(Exceptions::UnprocessableContent, exception_message)
        end
      end

      context 'missing credentials' do
        let(:credentials)       { nil }
        let(:app_required)      { true }
        let(:exception_message) { 'No Microsoft 365 app configured!' }

        include_examples 'failed attempt'
      end

      context 'missing client_id' do
        let(:credentials) do
          {
            client_secret: client_secret
          }
        end
        let(:app_required) { false }
        let(:exception_message) { "The required parameter 'client_id' is missing." }

        include_examples 'failed attempt'
      end

      context 'missing client_secret' do
        let(:credentials) do
          {
            client_id: client_id
          }
        end
        let(:app_required) { false }
        let(:exception_message) { "The required parameter 'client_secret' is missing." }

        include_examples 'failed attempt'
      end
    end
  end

  describe '.generate_authorize_url' do
    let(:state) { 'test_oauth_state' }

    it 'generates valid URL' do
      url = described_class.generate_authorize_url({ client_id: client_id }, state: state)
      expect(url).to eq("#{authorize_url}&state=#{state}")
    end

    it 'generates valid URL with tenant' do
      url = described_class.generate_authorize_url({ client_id: client_id, client_tenant: 'tenant' }, state: state)
      expect(url).to eq("#{authorize_url_with_tenant}&state=#{state}")
    end

    it 'refuses a tenant that is no part of a path' do
      expect { described_class.generate_authorize_url({ client_id: client_id, client_tenant: 'contoso#x' }) }.to raise_error(URI::InvalidComponentError)
    end

    it 'includes code_challenge and S256 method when given' do
      url = described_class.generate_authorize_url({ client_id: client_id }, state: state, code_challenge: 'abc123')
      expect(url).to include('code_challenge=abc123', 'code_challenge_method=S256')
    end
  end

  describe '.authorize_tokens_params' do
    let(:credentials) { { client_id: client_id, client_secret: client_secret } }

    it 'omits code_verifier when none is given' do
      params = described_class.authorize_tokens_params(credentials, authorization_code)
      expect(params).not_to have_key(:code_verifier)
    end

    it 'includes code_verifier when given' do
      params = described_class.authorize_tokens_params(credentials, authorization_code, code_verifier: 'verifier_value')
      expect(params[:code_verifier]).to eq('verifier_value')
    end
  end

  describe '.user_info' do
    it 'extracts user information from an unpadded base64url encoded id_token' do
      payload = Base64.urlsafe_encode64(JSON.generate({ email: 'j.mueller@example.com', name: 'Jürgen Müller?' }), padding: false)

      info = described_class.user_info("header.#{payload}.signature")
      expect(info).to include(email: 'j.mueller@example.com', name: 'Jürgen Müller?')
    end

    it 'extracts user information from id_token' do
      info = described_class.user_info(id_token)
      expect(info[:email]).to eq(email_address)
    end
  end

  describe '.update_client_secret' do
    let(:channel) do
      ENV['MICROSOFT365_USER'] = 'zammad@outlook.com'
      ENV['MICROSOFT365_CLIENT_ID']     = 'id1337'
      ENV['MICROSOFT365_CLIENT_SECRET'] = 'dummy'
      ENV['MICROSOFT365_CLIENT_TENANT'] = 'xxx'

      create(:microsoft365_channel)
    end

    let(:external_credential) { create(:external_credential, name: provider, credentials: { client_id: 'id1337', client_secret: 'dummy' }) }

    context 'when client_secret was updated' do
      context 'when secret is different' do
        before do
          channel.options[:auth][:client_secret] = 'dummy-other'
          channel.save!
        end

        it 'does not update the channel' do
          external_credential.update!(credentials: { client_id: 'id1337', client_secret: 'dummy-new' })

          expect(channel.reload.options[:auth][:client_secret]).to eq('dummy-other')
        end
      end

      context 'when secret is the same' do
        it 'updates the setting' do
          channel
          external_credential.update!(credentials: { client_id: 'id1337', client_secret: 'dummy-new' })

          expect(channel.reload.options[:auth][:client_secret]).to eq('dummy-new')
        end
      end
    end

    context 'with a notification channel' do
      let(:channel_provider) { provider }
      let(:channel_secret)   { 'dummy' }
      let(:notification_channel) do
        create(:email_notification_channel, options: {
                 outbound: { adapter: 'smtp', options: {} },
                 auth:     { provider: channel_provider, client_secret: channel_secret },
               })
      end

      before do
        notification_channel
        external_credential.update!(credentials: { client_id: 'id1337', client_secret: 'dummy-new' })
      end

      it 'updates the client secret of the channel' do
        expect(notification_channel.reload.options[:auth][:client_secret]).to eq('dummy-new')
      end

      context 'when secret is different' do
        let(:channel_secret) { 'dummy-other' }

        it 'does not update the channel' do
          expect(notification_channel.reload.options[:auth][:client_secret]).to eq('dummy-other')
        end
      end

      context 'when the channel was signed in at another provider' do
        let(:channel_provider) { 'microsoft_graph' }

        it 'does not update the channel' do
          expect(notification_channel.reload.options[:auth][:client_secret]).to eq(channel_secret)
        end
      end
    end
  end

  describe 'token requests' do
    let(:callback_url) { 'http://zammad.example.com/api/v1/external_credentials/microsoft365/callback' }
    let(:credentials)  { { client_id: '123', client_secret: '345', client_tenant: 'tenant' } }
    let(:answer)       { { 'access_token' => 'access-1', 'token_type' => 'Bearer', 'expires_in' => 3599, 'ext_expires_in' => 3599, 'scope' => 'scope-1', 'refresh_token' => 'refresh-1', 'id_token' => 'id-1' } }

    def form(request)
      Rack::Utils.parse_query(request.body)
    end

    before { freeze_time }

    describe '.authorize_tokens' do
      it 'posts the code with the client and the callback to the tenant, and gives every member of the answer with the time', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.to_json)

        expect(described_class.authorize_tokens(credentials, '567')).to eq(answer.symbolize_keys.merge(created_at: Time.zone.now))
        expect(a_request(:post, token_url_with_tenant).with { |request| form(request) == { 'client_secret' => '345', 'code' => '567', 'grant_type' => 'authorization_code', 'client_id' => '123', 'redirect_uri' => callback_url } }).to have_been_made
      end

      it 'leaves out a code that is nil, and sends one that is empty', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.to_json)

        described_class.authorize_tokens(credentials, nil)
        described_class.authorize_tokens(credentials, '')

        expect(a_request(:post, token_url_with_tenant).with { |request| form(request).keys == %w[client_secret grant_type client_id redirect_uri] }).to have_been_made
        expect(a_request(:post, token_url_with_tenant).with { |request| form(request).keys == %w[client_secret code grant_type client_id redirect_uri] && form(request)['code'] == '' }).to have_been_made
      end

      it 'sends the code verifier and no client secret for the multi-tenant app' do
        stub_request(:post, token_url).to_return(status: 200, body: answer.to_json)

        described_class.authorize_tokens({ client_id: '123' }, '567', code_verifier: 'verifier-1')

        expect(a_request(:post, token_url).with { |request| form(request) == { 'code' => '567', 'grant_type' => 'authorization_code', 'client_id' => '123', 'redirect_uri' => callback_url, 'code_verifier' => 'verifier-1' } }).to have_been_made
      end

      {
        'a refusal'                     => [400, { error: 'invalid_grant', error_description: 'Code expired.' }.to_json, 'Request failed! ERROR: invalid_grant ([withheld])'],
        'an error at HTTP 200'          => [200, { error: 'invalid_grant', error_description: 'Code expired.' }.to_json, 'Request failed! ERROR: invalid_grant ([withheld])'],
        'an outage with an OAuth error' => [503, { error: 'temporarily_unavailable', error_description: 'Try later.' }.to_json, 'Request failed! ERROR: temporarily_unavailable ([withheld])'],
        'an empty answer'               => [500, '', 'Request failed! (code: 500)'],
        'an answer that is no JSON'     => [502, '<html>Bad Gateway</html>', 'Request failed! (code: 502)'],
      }.each do |name, (status, body, message)|
        it "fails on #{name}" do
          stub_request(:post, token_url_with_tenant).to_return(status:, body:)

          expect { described_class.authorize_tokens(credentials, '567') }.to raise_error(Exceptions::UnprocessableContent, message)
        end
      end
    end

    describe 'a refusal whose answer holds a token' do
      let(:leaked)  { 'eyJ0eXAiOiJKV1QifQ.eyJzdWIiOiJ1c2VyLTEyMzQ1In0.c2lnLTk4NzY1' }
      let(:token)   { credentials.merge(provider: 'microsoft365', type: 'XOAUTH2', access_token: 'access-0', refresh_token: 'refresh-0', created_at: 51.minutes.ago) }
      let(:refusal) { { error: 'invalid_grant', error_description: "AADSTS70000: The grant #{leaked} is invalid." }.to_json }
      let(:logged)  { [] }

      before do
        stub_request(:post, token_url_with_tenant).to_return(status: 400, body: refusal)
        allow(Rails.logger).to receive(:error).and_wrap_original { |_original, message = nil| logged << message }
      end

      it 'names the token neither in the failure of a sign-in nor in the log', :aggregate_failures do
        expect { described_class.authorize_tokens(credentials, '567') }.to raise_error(Exceptions::UnprocessableContent, 'Request failed! ERROR: invalid_grant (AADSTS70000)')
        expect(logged).to include(start_with('Request failed! ERROR: invalid_grant (AADSTS70000, params: '))
        expect(logged.join).not_to include(leaked)
      end

      it 'names the token neither in the failure of a renewal nor in the log', :aggregate_failures do
        expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, 'Request failed! ERROR: invalid_grant (AADSTS70000)')
        expect(logged).to include(start_with('Request failed! ERROR: invalid_grant (AADSTS70000, params: '))
        expect(logged.join).not_to include(leaked)
      end
    end

    describe '.refresh_token' do
      let(:token) { credentials.merge(provider: 'microsoft365', type: 'XOAUTH2', access_token: 'access-0', refresh_token: 'refresh-0', created_at: 51.minutes.ago) }

      it 'keeps a token younger than 50 minutes without a request', :aggregate_failures do
        fresh = token.merge(created_at: 49.minutes.ago)

        expect(described_class.refresh_token(fresh)).to eq(fresh)
        expect(a_request(:post, token_url_with_tenant)).not_to have_been_made
      end

      it 'posts the refresh token with the client to the tenant, without a scope, and stores every member of the answer with the time', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.to_json)

        expect(described_class.refresh_token(token)).to eq(token.merge(answer.symbolize_keys).merge(created_at: Time.zone.now))
        expect(a_request(:post, token_url_with_tenant).with { |request| form(request) == { 'client_id' => '123', 'client_secret' => '345', 'refresh_token' => 'refresh-0', 'grant_type' => 'refresh_token' } }).to have_been_made
      end

      it 'keeps the refresh token where the answer sends none' do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.except('refresh_token').to_json)

        expect(described_class.refresh_token(token)).to include(refresh_token: 'refresh-0', access_token: 'access-1')
      end

      [nil, ''].each do |value|
        it "keeps the refresh token where the answer sends #{value.inspect} for it" do
          stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.merge('refresh_token' => value).to_json)

          expect(described_class.refresh_token(token)).to include(refresh_token: 'refresh-0', access_token: 'access-1')
        end
      end

      it 'sends no client secret for the multi-tenant app' do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.to_json)

        described_class.refresh_token(token.except(:client_secret))

        expect(a_request(:post, token_url_with_tenant).with { |request| form(request).keys == %w[client_id refresh_token grant_type] }).to have_been_made
      end

      it 'leaves out a refresh token that is nil, and sends one that is empty', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.to_json)

        described_class.refresh_token(token.merge(refresh_token: nil))
        described_class.refresh_token(token.merge(refresh_token: ''))

        expect(a_request(:post, token_url_with_tenant).with { |request| request.body == 'client_id=123&client_secret=345&grant_type=refresh_token' }).to have_been_made
        expect(a_request(:post, token_url_with_tenant).with { |request| request.body == 'client_id=123&client_secret=345&refresh_token=&grant_type=refresh_token' }).to have_been_made
      end

      it 'gives the new refresh token for the credentials of the CI job' do
        stub_request(:post, token_url).to_return(status: 200, body: answer.to_json)

        expect(described_class.refresh_token({ created_at: 30.days.ago, client_id: '123', client_secret: '345', client_tenant: nil, refresh_token: 'refresh-0' })).to include(refresh_token: 'refresh-1')
      end

      {
        'a refusal'                     => [400, { error: 'invalid_grant', error_description: 'Token expired.' }.to_json, 'Request failed! ERROR: invalid_grant ([withheld])'],
        'an outage with an OAuth error' => [503, { error: 'temporarily_unavailable', error_description: 'Try later.' }.to_json, 'Request failed! ERROR: temporarily_unavailable ([withheld])'],
        'an empty answer'               => [500, '', 'Request failed! (code: 500)'],
        'an empty answer at HTTP 200'   => [200, '', 'Request failed! (code: 200)'],
      }.each do |name, (status, body, message)|
        it "fails on #{name}" do
          stub_request(:post, token_url_with_tenant).to_return(status:, body:)

          expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, message)
        end
      end

      it 'fails on an answer that is no JSON' do
        stub_request(:post, token_url_with_tenant).to_return(status: 502, body: '<html>Bad Gateway</html>')

        expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, 'Request failed! (code: 502)')
      end

      it 'fails on an answer without an access token' do
        stub_request(:post, token_url_with_tenant).to_return(status: 200, body: answer.except('access_token').to_json)

        expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, 'The authorization server answered without an access token.')
      end

      it 'logs no byte of a broken answer', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_raise(Net::HTTPBadResponse.new('wrong status line: "{\"access_token\":\"sk-made-up-token\"}"'))
        allow(Rails.logger).to receive(:error)

        expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, 'Request failed! (code: 0)')
        expect(Rails.logger).to have_received(:error).with('OAuth token request failed: The token request got no usable answer (Net::HTTPBadResponse).')
        expect(Rails.logger).not_to have_received(:error).with(%r{sk-made-up-token})
      end

      it 'fails on a redirect without sending the refresh token on', :aggregate_failures do
        stub_request(:post, token_url_with_tenant).to_return(status: 302, headers: { 'Location' => 'https://elsewhere.example.com/token' })

        allow(Rails.logger).to receive(:error)

        expect { described_class.refresh_token(token) }.to raise_error(RuntimeError, 'Request failed! (code: 0)')
        expect(a_request(:any, %r{\Ahttps://elsewhere\.example\.com/})).not_to have_been_made
        expect(Rails.logger).to have_received(:error).with(%r{OAuth token request failed: .*redirect})
      end
    end
  end
end
