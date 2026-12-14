# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'External Credentials', type: :request do
  let(:admin) { create(:admin) }

  context 'without authentication' do
    describe '#index' do
      it 'returns 403 Forbidden' do
        get '/api/v1/external_credentials', as: :json

        expect(response).to have_http_status(:forbidden)
        expect(json_response).to include('error' => 'Authentication required')
      end
    end

    describe '#app_verify' do
      it 'returns 403 Forbidden' do
        post '/api/v1/external_credentials/facebook/app_verify', as: :json

        expect(response).to have_http_status(:forbidden)
        expect(json_response).to include('error' => 'Authentication required')
      end
    end

    describe '#link_account' do
      it 'returns 403 Forbidden' do
        get '/api/v1/external_credentials/facebook/link_account', as: :json

        expect(response).to have_http_status(:forbidden)
        expect(json_response).to include('error' => 'Authentication required')
      end
    end

    describe '#callback' do
      it 'returns 403 Forbidden' do
        get '/api/v1/external_credentials/facebook/callback', as: :json

        expect(response).to have_http_status(:forbidden)
        expect(json_response).to include('error' => 'Authentication required')
      end
    end
  end

  context 'authenticated as admin' do
    before { authenticated_as(admin, via: :browser) }

    describe '#index' do
      it 'responds with an array of ExternalCredential records' do
        get '/api/v1/external_credentials', as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response).to eq([])
      end

      context 'with expand=true URL parameters' do
        it 'responds with an array of ExternalCredential records and their association data' do
          get '/api/v1/external_credentials?expand=true', as: :json

          expect(response).to have_http_status(:ok)
          expect(json_response).to eq([])
        end
      end

      context 'with some content' do
        let(:credential) { create(:facebook_credential) }

        before { credential }

        it 'responds with sanitized data' do
          get '/api/v1/external_credentials?expand=true', as: :json

          expect(response).to have_http_status(:ok)
          expect(json_response).to include(
            include(
              'id'          => credential.id,
              'name'        => credential.name,
              'credentials' => {
                'application_id'     => credential[:credentials][:application_id],
                'application_secret' => SensitiveParamsHelper::SENSITIVE_MASK,
              }
            )
          )
        end
      end
    end

    context 'for Google with the notification target' do
      before do
        create(:external_credential, name: 'google', credentials: { client_id: 'id', client_secret: 'secret' })
      end

      describe '#link_account' do
        it 'remembers the target in the session', :aggregate_failures do
          get '/api/v1/external_credentials/google/link_account', params: { target: 'notification' }

          expect(response).to have_http_status(:redirect)
          expect(session[:notification]).to be(true)
        end

        it 'refuses a provider without notification delivery' do
          get '/api/v1/external_credentials/facebook/link_account', params: { target: 'notification' }

          expect(response).to have_http_status(:unprocessable_content)
        end

        it 'refuses an unknown provider' do
          get '/api/v1/external_credentials/unknown/link_account', params: { target: 'notification' }

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include('Unknown provider')
        end

        it 'refuses as online service' do
          Setting.set('system_online_service', true)

          get '/api/v1/external_credentials/google/link_account', params: { target: 'notification' }

          expect(response).to have_http_status(:forbidden)
        end
      end

      describe '#callback' do
        let(:channel) { create(:email_notification_channel, :google) }

        before do
          allow(ExternalCredential).to receive(:link_account).and_return(channel)
        end

        it 'hands the target over from the session and returns to the sender step of the channel page', :aggregate_failures do
          get '/api/v1/external_credentials/google/link_account', params: { target: 'notification' }
          get '/api/v1/external_credentials/google/callback', params: { code: 'code' }

          expect(ExternalCredential).to have_received(:link_account).with('google', anything, include('notification' => true))
          expect(response).to redirect_to(%r{/#channels/google/notification/#{channel.id}\z})
        end

        it 'ignores a target given to the callback itself' do
          get '/api/v1/external_credentials/google/link_account'
          get '/api/v1/external_credentials/google/callback', params: { code: 'code', notification: 'true' }

          expect(ExternalCredential).to have_received(:link_account).with('google', anything, include('notification' => false))
        end

        context 'when the sign-in cannot be used' do
          before do
            allow(ExternalCredential).to receive(:link_account)
              .and_raise(Exceptions::UnprocessableContent, 'Authentication failed. (smtp.gmail.com: 535 5.7.139 see https://example.com/help)')
          end

          it 'returns to the channel page with the reason and forgets the target', :aggregate_failures do
            get '/api/v1/external_credentials/google/link_account', params: { target: 'notification' }
            get '/api/v1/external_credentials/google/callback', params: { code: 'code' }

            expect(response).to redirect_to(
              %r{/#channels/google/error/notification_failed/param/Authentication%20failed\.%20%28smtp\.gmail\.com%3A%20535%205\.7\.139%20see%20https%3A%2F%2Fexample\.com%2Fhelp%29\z}
            )
            expect(session[:notification]).to be_nil
          end

          it 'leaves the sign-in of an email account alone' do
            get '/api/v1/external_credentials/google/link_account'
            get '/api/v1/external_credentials/google/callback', params: { code: 'code' }

            expect(response).to have_http_status(:unprocessable_content)
          end
        end
      end

      describe '#callback when Google refuses to exchange the code' do
        before do
          stub_request(:post, 'https://accounts.google.com/o/oauth2/token')
            .to_return(status: 401, body: { error: 'invalid_client', error_description: 'Unauthorized' }.to_json)
        end

        it 'returns to the channel page with the reason' do
          get '/api/v1/external_credentials/google/link_account', params: { target: 'notification' }
          get '/api/v1/external_credentials/google/callback', params: { code: 'code', state: session[:request_token] }

          expect(response).to redirect_to(
            %r{/#channels/google/error/notification_failed/param/Request%20failed%21%20ERROR%3A%20invalid_client%20%28%5Bwithheld%5D%29\z}
          )
        end
      end
    end

    context 'for Microsoft 365 with the notification target and a shared mailbox' do
      let(:channel) { create(:email_notification_channel, :google) }

      before do
        create(:external_credential, name: 'microsoft365', credentials: { client_id: 'id', client_secret: 'secret', client_tenant: 'tenant' })
        allow(ExternalCredential).to receive(:link_account).and_return(channel)
      end

      it 'hands the shared mailbox over from the session' do
        get '/api/v1/external_credentials/microsoft365/link_account', params: { target: 'notification', shared_mailbox: 'shared@example.com' }
        get '/api/v1/external_credentials/microsoft365/callback', params: { code: 'code' }

        expect(ExternalCredential).to have_received(:link_account)
          .with('microsoft365', anything, include('notification' => true, 'shared_mailbox' => 'shared@example.com'))
      end
    end

    context 'for Microsoft 365 with and without the notification target' do
      before do
        create(:external_credential, name: 'microsoft365', credentials: { client_id: 'id', client_secret: 'secret', client_tenant: 'tenant' })
      end

      def requested_scope
        Rack::Utils.parse_query(URI(response.location).query)['scope']
      end

      it 'asks Microsoft for the scopes of sending only' do
        get '/api/v1/external_credentials/microsoft365/link_account', params: { target: 'notification' }

        expect(requested_scope).to eq('https://outlook.office.com/SMTP.Send offline_access openid profile')
      end

      it 'asks for the scopes of an email account without the target, also with a notification parameter' do
        get '/api/v1/external_credentials/microsoft365/link_account', params: { notification: 'true' }

        expect(requested_scope).to include('IMAP.AccessAsUser.All')
      end
    end

    context 'for Microsoft 365 in online service mode with a multi_tenant_app credential (PKCE)' do
      let(:client_id)     { 'pkce_client' }
      let(:client_secret) { 'pkce_secret' }

      before do
        Setting.set('system_online_service', true)
        create(:external_credential, name: 'microsoft365', credentials: { client_id: client_id, client_secret: client_secret, multi_tenant_app: true })
      end

      describe '#link_account' do
        it 'redirects with code_challenge and stores the code_verifier in the session', :aggregate_failures do
          get '/api/v1/external_credentials/microsoft365/link_account'

          expect(response).to have_http_status(:redirect)
          expect(response.location).to include('code_challenge=', '&code_challenge_method=S256')
          expect(session[:code_verifier]).to be_present
        end
      end
    end

    context 'for Facebook' do
      let(:invalid_credentials) do
        { application_id: 123, application_secret: 123 }
      end

      describe '#app_verify' do
        describe 'failure cases' do
          context 'when permission for Facebook channel is deactivated' do
            before { Permission.find_by(name: 'admin.channel_facebook').update(active: false) }

            it 'returns 403 Forbidden with internal (Zammad) error' do
              post '/api/v1/external_credentials/facebook/app_verify', as: :json
              expect(response).to have_http_status(:forbidden)
              expect(json_response).to include('error' => 'User authorization failed.')
            end
          end

          context 'with no credentials' do
            it 'returns 200 with internal (Zammad) error' do
              post '/api/v1/external_credentials/facebook/app_verify', as: :json

              expect(response).to have_http_status(:ok)
              expect(json_response).to include('error' => "The required parameter 'application_id' is missing.")
            end
          end

          context 'with invalid credentials, via request params' do
            it 'returns 200 with remote (Facebook auth) error', :use_vcr do
              post '/api/v1/external_credentials/facebook/app_verify', params: invalid_credentials, as: :json

              expect(response).to have_http_status(:ok)
              expect(json_response).to include('error' => 'type: OAuthException, code: 101, message: Error validating application. Cannot get application info due to a system error., fbtrace_id: Ggs96Qoszeb [HTTP 400]')
            end
          end

          context 'with invalid credentials, via ExternalCredential record' do
            before { create(:facebook_credential, credentials: invalid_credentials) }

            it 'returns 200 with remote (Facebook auth) error', :use_vcr do
              post '/api/v1/external_credentials/facebook/app_verify', as: :json

              expect(response).to have_http_status(:ok)
              expect(json_response).to include('error' => 'type: OAuthException, code: 101, message: Error validating application. Cannot get application info due to a system error., fbtrace_id: GZPegj7a6Qi [HTTP 400]')
            end
          end
        end
      end

      describe '#link_account' do
        describe 'failure cases' do
          context 'with no credentials' do
            it 'returns 422 unprocessable content with internal (Zammad) error' do
              get '/api/v1/external_credentials/facebook/link_account', as: :json

              expect(response).to have_http_status(:unprocessable_content)
              expect(json_response).to include('error' => 'No Facebook app configured!')
            end
          end

          context 'with invalid credentials, via request params' do
            it 'returns 422 unprocessable content with internal (Zammad) error' do
              get '/api/v1/external_credentials/facebook/link_account', params: invalid_credentials, as: :json

              expect(response).to have_http_status(:unprocessable_content)
              expect(json_response).to include('error' => 'No Facebook app configured!')
            end
          end

          context 'with invalid credentials, via ExternalCredential record' do
            before { create(:facebook_credential, credentials: invalid_credentials) }

            it 'returns 500 with remote (Facebook auth) error', :use_vcr do
              get '/api/v1/external_credentials/facebook/link_account', as: :json

              expect(response).to have_http_status(:internal_server_error)
              expect(json_response).to include('error' => 'type: OAuthException, code: 101, message: Error validating application. Cannot get application info due to a system error., fbtrace_id: GHQfpOGoO6+ [HTTP 400]')
            end
          end
        end
      end

      describe '#callback' do
        describe 'failure cases' do
          context 'with no credentials' do
            it 'returns 422 unprocessable content with internal (Zammad) error' do
              get '/api/v1/external_credentials/facebook/callback', as: :json

              expect(response).to have_http_status(:unprocessable_content)
              expect(json_response).to include('error' => 'No Facebook app configured!')
            end
          end

          context 'with invalid credentials, via request params' do
            it 'returns 422 unprocessable content with internal (Zammad) error' do
              get '/api/v1/external_credentials/facebook/callback', params: invalid_credentials, as: :json

              expect(response).to have_http_status(:unprocessable_content)
              expect(json_response).to include('error' => 'No Facebook app configured!')
            end
          end

          context 'with invalid credentials, via ExternalCredential record' do
            before { create(:facebook_credential, credentials: invalid_credentials) }

            it 'returns 500 with remote (Facebook auth) error', :use_vcr do
              get '/api/v1/external_credentials/facebook/callback', as: :json

              expect(response).to have_http_status(:internal_server_error)
              expect(json_response).to include('error' => 'type: OAuthException, code: 101, message: Error validating application. Cannot get application info due to a system error., fbtrace_id: FEdFTInow6l [HTTP 400]')
            end
          end
        end
      end
    end
  end

  describe '#app_verify without a submitted secret' do
    shared_examples 'not returning the stored secret' do |provider:, permission:, secret_key:|
      let(:user)          { create(:user, roles: [create(:role, permission_names: [permission])]) }
      let(:stored_secret) { external_credential.credentials[secret_key] }

      before { authenticated_as(user) }

      it 'responds without the stored secret', :aggregate_failures do
        post "/api/v1/external_credentials/#{provider}/app_verify", as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response).to include('attributes')
        expect(json_response['attributes']).not_to have_key(secret_key)
        expect(response.body).not_to include(stored_secret)
      end

      it 'responds without the stored secret when a blank secret is submitted', :aggregate_failures do
        post "/api/v1/external_credentials/#{provider}/app_verify", params: { secret_key => '' }, as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response['attributes']).to include(secret_key => '')
        expect(response.body).not_to include(stored_secret)
      end
    end

    context 'with Google' do
      let!(:external_credential) { create(:google_credential) }

      include_examples 'not returning the stored secret', provider: 'google', permission: 'admin.channel_google', secret_key: 'client_secret'
    end

    context 'with Microsoft 365' do
      let!(:external_credential) { create(:microsoft365_credential) }

      include_examples 'not returning the stored secret', provider: 'microsoft365', permission: 'admin.channel_microsoft365', secret_key: 'client_secret'

      context 'with a stored multi-tenant app' do
        let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.channel_microsoft365'])]) }

        before do
          external_credential.update!(credentials: external_credential.credentials.merge('multi_tenant_app' => true))
          authenticated_as(user)
        end

        it 'responds with the stored non-secret app settings', :aggregate_failures do
          post '/api/v1/external_credentials/microsoft365/app_verify', params: { client_id: 'submitted', client_secret: 'submitted' }, as: :json

          expect(json_response['attributes']).to include(
            'client_id'        => 'submitted',
            'client_secret'    => 'submitted',
            'client_tenant'    => external_credential.credentials['client_tenant'],
            'multi_tenant_app' => true,
          )
        end
      end
    end

    context 'with Microsoft Graph' do
      let!(:external_credential) { create(:microsoft_graph_credential) }

      include_examples 'not returning the stored secret', provider: 'microsoft_graph', permission: 'admin.channel_microsoft_graph', secret_key: 'client_secret'
    end

    context 'with Facebook' do
      let!(:external_credential) { create(:facebook_credential, credentials: { application_id: SecureRandom.uuid, application_secret: SecureRandom.urlsafe_base64(40) }) }

      before do
        allow(Koala::Facebook::OAuth).to receive(:new)
          .and_return(instance_double(Koala::Facebook::OAuth, get_app_access_token: 'token', url_for_oauth_code: 'https://www.facebook.com/dialog/oauth'))
      end

      include_examples 'not returning the stored secret', provider: 'facebook', permission: 'admin.channel_facebook', secret_key: 'application_secret'
    end

    context 'with Exchange' do
      let!(:external_credential) { create(:external_credential, name: 'exchange', credentials: { client_id: SecureRandom.uuid, client_secret: SecureRandom.urlsafe_base64(40) }) }

      include_examples 'not returning the stored secret', provider: 'exchange', permission: 'admin', secret_key: 'client_secret'
    end
  end
end
