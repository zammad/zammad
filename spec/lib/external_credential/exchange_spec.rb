# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ExternalCredential::Exchange do
  describe '.link_account' do
    let(:request_token) { 'test_oauth_state' }

    context 'when OAuth state is invalid' do
      it 'raises an error' do
        expect do
          described_class.link_account(request_token, { state: 'wrong_state' })
        end.to raise_error(Exceptions::UnprocessableContent, 'Invalid OAuth state parameter.')
      end
    end
  end

  describe '.refresh_token' do
    # https://github.com/zammad/zammad/issues/4454
    context 'when Exchange integration is not configured at all' do
      before do
        Setting.set('exchange_oauth', {})
        Setting.set('exchange_integration', true)
      end

      it 'does always return a value' do
        expect(described_class.refresh_token).to be_truthy
      end
    end

    # https://github.com/zammad/zammad/issues/4961
    context 'when Exchange integration is not enabled' do
      before do
        Setting.set('exchange_integration', false)
      end

      it 'does always return a value' do
        expect(described_class.refresh_token).to be_truthy
      end
    end
  end

  describe '.update_client_secret' do
    let(:external_credential) { create(:external_credential, name: 'exchange', credentials:) }
    let(:credentials)         { { client_id: 'id1337', client_secret: 'dummy' } }

    context 'when Exchange integration is not completely configured' do
      before do
        Setting.set('exchange_oauth', { client_id: 'id1337' })
      end

      it 'does not update the setting' do
        external_credential.update!(credentials: credentials)

        expect(Setting.get('exchange_oauth')).to eq({ 'client_id' => 'id1337' })
      end
    end

    context 'when Exchange integration is completely configured' do
      before do
        Setting.set('exchange_oauth', { client_id: 'id1337', client_secret: 'dummy' })
      end

      context 'when client_secret is different' do
        let(:credentials)         { { client_id: 'id1337', client_secret: 'dummy-other' } }

        it 'does not update the setting' do
          external_credential.update!(credentials: credentials.merge(client_secret: 'new-dummy'))

          expect(Setting.get('exchange_oauth')).to eq({ 'client_id' => 'id1337', 'client_secret' => 'dummy' })
        end
      end

      context 'when client_secret is the same' do
        it 'does update the setting' do
          external_credential.update!(credentials: credentials.merge(client_secret: 'new-dummy'))

          expect(Setting.get('exchange_oauth')).to eq({ 'client_id' => 'id1337', 'client_secret' => 'new-dummy' })
        end
      end
    end
  end

  describe '.generate_authorize_url' do
    it 'sends the browser to the tenant with the parameters in alphabetical order' do
      expect(described_class.generate_authorize_url({ client_id: '123', client_tenant: 'tenant' }, state: 'state-1'))
        .to eq('https://login.microsoftonline.com/tenant/oauth2/v2.0/authorize?access_type=offline&client_id=123&prompt=login&redirect_uri=http%3A%2F%2Fzammad.example.com%2Fapi%2Fv1%2Fexternal_credentials%2Fexchange%2Fcallback&response_type=code&scope=https%3A%2F%2Foutlook.office365.com%2FEWS.AccessAsUser.All+offline_access+openid+profile+email&state=state-1')
    end

    it 'refuses a tenant that is no part of a path' do
      expect { described_class.generate_authorize_url({ client_id: '123', client_tenant: 'contoso#x' }) }.to raise_error(URI::InvalidComponentError)
    end
  end

  describe '.user_info' do
    it 'extracts user information from an unpadded base64url encoded id_token' do
      payload = Base64.urlsafe_encode64(JSON.generate({ email: 'j.mueller@example.com', name: 'Jürgen Müller?' }), padding: false)

      info = described_class.user_info("header.#{payload}.signature")
      expect(info).to include(email: 'j.mueller@example.com', name: 'Jürgen Müller?')
    end
  end

  describe 'token requests' do
    let(:token_url)    { 'https://login.microsoftonline.com/tenant/oauth2/v2.0/token' }
    let(:callback_url) { 'http://zammad.example.com/api/v1/external_credentials/exchange/callback' }
    let(:credentials)  { { client_id: '123', client_secret: '345', client_tenant: 'tenant' } }
    let(:id_token)     { "header.#{Base64.urlsafe_encode64({ preferred_username: 'ews@example.com' }.to_json, padding: false)}.signature" }
    let(:answer)       { { 'access_token' => 'access-1', 'token_type' => 'Bearer', 'expires_in' => 3599, 'ext_expires_in' => 3599, 'scope' => 'scope-1', 'refresh_token' => 'refresh-1', 'id_token' => id_token } }

    def form(request)
      Rack::Utils.parse_query(request.body)
    end

    before { freeze_time }

    describe '.authorize_tokens' do
      it 'posts the code with the client and the callback to the tenant, and gives every member of the answer with the time', :aggregate_failures do
        stub_request(:post, token_url).to_return(status: 200, body: answer.to_json)

        expect(described_class.authorize_tokens(credentials, '567')).to eq(answer.symbolize_keys.merge(created_at: Time.zone.now))
        expect(a_request(:post, token_url).with { |request| form(request) == { 'client_secret' => '345', 'code' => '567', 'grant_type' => 'authorization_code', 'client_id' => '123', 'redirect_uri' => callback_url } }).to have_been_made
      end

      {
        'a refusal'                     => [400, { error: 'invalid_grant', error_description: 'Code expired.' }.to_json, 'Request failed! ERROR: invalid_grant ([withheld])'],
        'an outage with an OAuth error' => [503, { error: 'temporarily_unavailable', error_description: 'Try later.' }.to_json, 'Request failed! ERROR: temporarily_unavailable ([withheld])'],
        'an empty answer'               => [500, '', 'Request failed! (code: 500)'],
      }.each do |name, (status, body, message)|
        it "fails on #{name}" do
          stub_request(:post, token_url).to_return(status:, body:)

          expect { described_class.authorize_tokens(credentials, '567') }.to raise_error(RuntimeError, message)
        end
      end

      it 'fails on an answer that is no JSON' do
        stub_request(:post, token_url).to_return(status: 502, body: '<html>Bad Gateway</html>')

        expect { described_class.authorize_tokens(credentials, '567') }.to raise_error(RuntimeError, 'Request failed! (code: 502)')
      end
    end

    describe '.link_account' do
      let(:request_token) { 'state-1' }

      before { create(:external_credential, name: 'exchange', credentials:) }

      it 'stores every member of the answer with the user, the client and the status' do
        stub_request(:post, token_url).to_return(status: 200, body: answer.to_json)

        described_class.link_account(request_token, { state: request_token, code: '567' })

        expect(Setting.get('exchange_oauth').to_h.symbolize_keys).to eq(answer.symbolize_keys.merge(created_at: Time.zone.now, user: 'ews@example.com', client_id: '123', client_secret: '345', client_tenant: 'tenant', status: 200))
      end

      it 'fails on an answer without an access token' do
        stub_request(:post, token_url).to_return(status: 200, body: answer.except('access_token').to_json)

        expect { described_class.link_account(request_token, { state: request_token, code: '567' }) }.to raise_error(Exceptions::UnprocessableContent, 'No access_token for authorization request found!')
      end
    end

    describe '.refresh_token' do
      let(:config) { credentials.merge(access_token: 'access-0', refresh_token: 'refresh-0', user: 'ews@example.com', status: 200, created_at: 51.minutes.ago) }

      before do
        Setting.set('exchange_integration', true)
        Setting.set('exchange_oauth', config)
      end

      it 'keeps a token younger than 50 minutes without a request', :aggregate_failures do
        Setting.set('exchange_oauth', config.merge(created_at: 49.minutes.ago))

        expect(described_class.refresh_token).to include(access_token: 'access-0')
        expect(a_request(:post, token_url)).not_to have_been_made
      end

      it 'posts the refresh token with the client to the tenant and stores every member of the answer with the time and the status', :aggregate_failures do
        stub_request(:post, token_url).to_return(status: 200, body: answer.to_json)

        described_class.refresh_token

        expect(Setting.get('exchange_oauth').to_h.symbolize_keys).to eq(config.merge(answer.symbolize_keys).merge(created_at: Time.zone.now, status: 200))
        expect(a_request(:post, token_url).with { |request| form(request) == { 'client_id' => '123', 'client_secret' => '345', 'refresh_token' => 'refresh-0', 'grant_type' => 'refresh_token' } }).to have_been_made
      end

      [nil, ''].each do |value|
        it "keeps the refresh token where the answer sends #{value.inspect} for it" do
          stub_request(:post, token_url).to_return(status: 200, body: answer.merge('refresh_token' => value).to_json)

          described_class.refresh_token

          expect(Setting.get('exchange_oauth')).to include(refresh_token: 'refresh-0', access_token: 'access-1')
        end
      end

      it 'keeps the refresh token where the answer sends none' do
        stub_request(:post, token_url).to_return(status: 200, body: answer.except('refresh_token').to_json)

        described_class.refresh_token

        expect(Setting.get('exchange_oauth')).to include(refresh_token: 'refresh-0', access_token: 'access-1')
      end

      context 'with a refusal' do
        before { stub_request(:post, token_url).to_return(status: 400, body: { error: 'invalid_grant', error_description: 'Token expired.' }.to_json) }

        it 'fails, keeps the tokens, stores the status and logs the request without its secrets', :aggregate_failures do
          expect { described_class.refresh_token }.to raise_error(RuntimeError, 'Request failed! ERROR: invalid_grant ([withheld])')
          expect(Setting.get('exchange_oauth')).to include(access_token: 'access-0', refresh_token: 'refresh-0', status: 400)
          expect(HttpLog.last).to have_attributes(direction: 'out', facility: 'EWS', url: token_url, status: '400', method: 'refresh_token')
          expect(HttpLog.last.request[:content]).to eq({ client_id: '123', grant_type: 'refresh_token' }.as_json)
          expect(HttpLog.last.response[:content]).to eq({ 'error' => 'invalid_grant', 'error_description' => '[withheld]' })
        end
      end

      context 'with a refusal that carries more than the failure' do
        let(:failure) { { 'error' => 'invalid_grant', 'error_description' => 'AADSTS70000: Token expired.', 'error_codes' => [70_000], 'timestamp' => '2026-12-10 10:00:00Z', 'trace_id' => '0000aaaa-11bb-22cc-33dd-444444eeeeee', 'correlation_id' => '5555ffff-66aa-77bb-88cc-999999dddddd', 'error_uri' => 'https://login.example.com/error?code=70000', 'suberror' => 'bad_token' } }

        before { stub_request(:post, token_url).to_return(status: 400, body: failure.merge('access_token' => 'access-9', 'refresh_token' => 'refresh-9', 'id_token' => 'id-9').to_json) }

        it 'logs only the checked identifiers of the failure', :aggregate_failures do
          expect { described_class.refresh_token }.to raise_error(
            RuntimeError,
            'Request failed! ERROR: invalid_grant (AADSTS70000, Trace ID: 0000aaaa-11bb-22cc-33dd-444444eeeeee, Correlation ID: 5555ffff-66aa-77bb-88cc-999999dddddd, Timestamp: 2026-12-10 10:00:00Z)'
          )
          expect(HttpLog.last.response[:content]).to eq(failure.merge('error_description' => 'AADSTS70000, Trace ID: 0000aaaa-11bb-22cc-33dd-444444eeeeee, Correlation ID: 5555ffff-66aa-77bb-88cc-999999dddddd, Timestamp: 2026-12-10 10:00:00Z', 'error_uri' => '[withheld]', 'suberror' => '[withheld]'))
        end
      end

      context 'with a refusal whose answer holds a token' do
        let(:leaked) { 'eyJ0eXAiOiJKV1QifQ.eyJzdWIiOiJ1c2VyLTEyMzQ1In0.c2lnLTk4NzY1' }

        before { stub_request(:post, token_url).to_return(status: 400, body: { error: 'invalid_grant', error_description: "AADSTS70000: The grant #{leaked} is invalid.", trace_id: leaked }.to_json) }

        it 'names the token neither in the failure nor in the HTTP log', :aggregate_failures do
          expect { described_class.refresh_token }.to raise_error(RuntimeError, 'Request failed! ERROR: invalid_grant (AADSTS70000)')
          expect(HttpLog.last.response[:content]).to eq({ 'error' => 'invalid_grant', 'error_description' => 'AADSTS70000', 'trace_id' => '[withheld]' })
        end
      end

      context 'with an empty answer' do
        before { stub_request(:post, token_url).to_return(status: 500, body: '') }

        it 'fails, stores the status and logs that no answer came', :aggregate_failures do
          expect { described_class.refresh_token }.to raise_error(RuntimeError, 'Request failed! (code: 500)')
          expect(Setting.get('exchange_oauth')).to include(status: 500)
          expect(HttpLog.last).to have_attributes(facility: 'EWS', status: '500')
          expect(HttpLog.last.response[:content]).to be(false)
        end
      end

      it 'fails on an answer that is no JSON, stores the status and logs that no usable answer came', :aggregate_failures do
        stub_request(:post, token_url).to_return(status: 502, body: '<html>Bad Gateway</html>')

        expect { described_class.refresh_token }.to raise_error(RuntimeError, 'Request failed! (code: 502)')
        expect(Setting.get('exchange_oauth')).to include(access_token: 'access-0', status: 502)
        expect(HttpLog.last.response[:content]).to be(false)
      end

      it 'fails on an answer without an access token, and logs none of its tokens', :aggregate_failures do
        stub_request(:post, token_url).to_return(status: 200, body: answer.except('access_token').to_json)

        expect { described_class.refresh_token }.to raise_error(RuntimeError, 'The authorization server answered without an access token.')
        expect(Setting.get('exchange_oauth')).to include(access_token: 'access-0', refresh_token: 'refresh-0', status: 0)
        expect(HttpLog.last.response[:content]).to be(false)
      end

      it 'fails on a redirect without sending the refresh token on', :aggregate_failures do
        stub_request(:post, token_url).to_return(status: 302, headers: { 'Location' => 'https://elsewhere.example.com/token' })

        expect { described_class.refresh_token }.to raise_error(RuntimeError, 'Request failed! (code: 0)')
        expect(a_request(:any, %r{\Ahttps://elsewhere\.example\.com/})).not_to have_been_made
      end
    end
  end
end
