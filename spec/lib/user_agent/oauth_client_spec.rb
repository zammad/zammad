# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe UserAgent::OAuthClient, :aggregate_failures do
  let(:token_endpoint) { 'https://auth.example.com/oauth2/token' }
  let(:token_answer)   { { 'access_token' => 'access-1', 'token_type' => 'Bearer', 'expires_in' => 3600, 'refresh_token' => 'refresh-1', 'scope' => 'mail.read' } }

  def answer(body, status: 200)
    { status:, body: body.is_a?(String) ? body : body.to_json, headers: { 'Content-Type' => 'application/json' } }
  end

  def form(request)
    Rack::Utils.parse_query(request.body)
  end

  def token_request(params = { 'grant_type' => 'refresh_token', 'refresh_token' => 'refresh-0' }, **)
    described_class.token_request(token_endpoint, params, **)
  end

  describe '.pkce' do
    it 'gives a fresh verifier and its S256 challenge' do
      pkce = described_class.pkce

      expect(pkce.code_verifier).to match(%r{\A[A-Za-z0-9_-]{43,128}\z})
      expect(pkce.code_challenge).to eq(described_class.code_challenge(pkce.code_verifier))
      expect(described_class.pkce.code_verifier).not_to eq(pkce.code_verifier)
    end
  end

  describe '.code_challenge' do
    it 'computes the challenge of the example in RFC 7636 appendix B' do
      expect(described_class.code_challenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk')).to eq('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM')
    end
  end

  describe '.authorization_url' do
    it 'appends the parameters to the query of the endpoint as given and in their order' do
      url = described_class.authorization_url(
        'https://auth.example.com/authorize?tenant=example',
        { 'response_type' => 'code', 'client_id' => 'zammad', 'redirect_uri' => 'https://zammad.example.com/callback', 'scope' => 'mail.read offline_access', 'state' => nil, 'prompt' => '' },
      )

      expect(url).to eq('https://auth.example.com/authorize?tenant=example&response_type=code&client_id=zammad&redirect_uri=https%3A%2F%2Fzammad.example.com%2Fcallback&scope=mail.read+offline_access&state&prompt=')
    end

    it 'gives the endpoint without a query where it has none and no parameter is given' do
      expect(described_class.authorization_url('https://auth.example.com/authorize', {})).to eq('https://auth.example.com/authorize')
    end
  end

  describe '.exchange_code' do
    it 'posts the code with the grant type and the other parameters as a form' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      described_class.exchange_code(token_endpoint, code: 'code-1', params: { client_id: 'zammad', client_secret: 'secret-1', redirect_uri: 'https://zammad.example.com/callback', code_verifier: 'verifier-1' })

      expect(a_request(:post, token_endpoint).with do |request|
        request.headers['Content-Type'] == 'application/x-www-form-urlencoded' && form(request) == {
          'grant_type' => 'authorization_code', 'code' => 'code-1', 'client_id' => 'zammad', 'client_secret' => 'secret-1',
          'redirect_uri' => 'https://zammad.example.com/callback', 'code_verifier' => 'verifier-1'
        }
      end).to have_been_made
    end

    it 'keeps the grant type and the code against parameters that name them too' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      described_class.exchange_code(token_endpoint, code: 'code-1', params: { 'grant_type' => 'client_credentials', code: 'code-2' })

      expect(a_request(:post, token_endpoint).with { |request| form(request) == { 'grant_type' => 'authorization_code', 'code' => 'code-1' } }).to have_been_made
    end
  end

  describe '.refresh' do
    it 'posts the refresh token with the grant type and the other parameters as a form' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      described_class.refresh(token_endpoint, refresh_token: 'refresh-0', params: { 'client_id' => 'zammad', 'scope' => 'mail.read' })

      expect(a_request(:post, token_endpoint).with { |request| form(request) == { 'grant_type' => 'refresh_token', 'refresh_token' => 'refresh-0', 'client_id' => 'zammad', 'scope' => 'mail.read' } }).to have_been_made
    end
  end

  describe 'Tokens#renewal' do
    it 'keeps a new refresh token' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      expect(token_request.renewal).to eq(token_answer)
    end

    [nil, ''].each do |value|
      it "leaves out a refresh token that is #{value.inspect}" do
        stub_request(:post, token_endpoint).to_return(answer(token_answer.merge('refresh_token' => value)))

        expect(token_request.renewal).to eq(token_answer.except('refresh_token'))
      end
    end
  end

  describe '.client_credentials' do
    it 'posts the parameters with the grant type as a form, in their order' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer.except('refresh_token')))

      described_class.client_credentials(token_endpoint, params: { client_id: 'zammad', client_secret: 'secret-1', scope: 'mail.send', grant_type: 'password' })

      expect(a_request(:post, token_endpoint).with { |request| request.body == 'client_id=zammad&client_secret=secret-1&scope=mail.send&grant_type=client_credentials' }).to have_been_made
    end
  end

  describe '.token_request' do
    it 'sends the parameters as given, an empty one and one that is nil included' do
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      token_request({ grant_type: 'refresh_token', refresh_token: 'refresh-0', client_secret: '', resource: nil })

      expect(a_request(:post, token_endpoint).with { |request| request.body == 'grant_type=refresh_token&refresh_token=refresh-0&client_secret=&resource' }).to have_been_made
    end

    it "passes the caller's options to UserAgent, apart from logging and JSON, and refuses redirects" do
      allow(UserAgent).to receive(:post).and_call_original
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      expect { token_request(open_timeout: 5, headers: { 'Accept' => 'application/json' }, json: true, log: { facility: 'OAuth' }) }.not_to change(HttpLog, :count)
      expect(UserAgent).to have_received(:post).with(token_endpoint, anything, { open_timeout: 5, headers: { 'Accept' => 'application/json' }, do_not_follow_redirects: true })
      expect(a_request(:post, token_endpoint).with(headers: { 'Accept' => 'application/json' })).to have_been_made
    end

    it "never turns on UserAgent's dump of the request and the answer" do
      allow(UserAgent).to receive(:post).and_call_original
      stub_request(:post, token_endpoint).to_return(answer(token_answer))

      token_request(debug: true, open_timeout: 5)

      expect(UserAgent).to have_received(:post).with(token_endpoint, anything, { open_timeout: 5, do_not_follow_redirects: true })
    end

    it 'does not catch the refusal of an address by the guard the caller asks for' do
      expect { described_class.token_request('https://10.0.0.5/token', {}, validate_safety: { allow_private: false, allow_loopback: false }) }
        .to raise_error(HostnameSafetyCheck::SafetyError)
    end

    context 'with a token answer' do
      it 'gives the checked members and the answer as received' do
        stub_request(:post, token_endpoint).to_return(answer(token_answer.merge('id_token' => 'id-1', 'ext_expires_in' => 7200)))

        expect(token_request).to have_attributes(
          access_token:  'access-1',
          token_type:    'Bearer',
          expires_in:    3600,
          refresh_token: 'refresh-1',
          scope:         'mail.read',
          answer:        token_answer.merge('id_token' => 'id-1', 'ext_expires_in' => 7200),
        )
      end

      it 'gives none for the optional members that are not sent or null' do
        stub_request(:post, token_endpoint).to_return(answer({ 'access_token' => 'access-1', 'token_type' => 'Bearer', 'refresh_token' => nil }))

        expect(token_request).to have_attributes(access_token: 'access-1', token_type: 'Bearer', expires_in: nil, refresh_token: nil, scope: nil)
      end

      { '3600' => 3600, 0 => 0, '0' => 0, '' => nil }.each do |expires_in, seconds|
        it "reads the expiry #{expires_in.inspect} as #{seconds.inspect}" do
          stub_request(:post, token_endpoint).to_return(answer(token_answer.merge('expires_in' => expires_in)))

          expect(token_request.expires_in).to eq(seconds)
        end
      end
    end

    context 'with a successful answer that is no token answer' do
      {
        'no access token'                  => [{ 'access_token' => nil }, 'access_token', 'The authorization server answered without an access token.'],
        'an empty access token'            => [{ 'access_token' => '' }, 'access_token', 'The authorization server answered without an access token.'],
        'a number as access token'         => [{ 'access_token' => 12_345 }, 'access_token', 'The authorization server answered with an invalid access token.'],
        'no token type'                    => [{ 'token_type' => nil }, 'token_type', 'The authorization server answered without a token type.'],
        'an empty token type'              => [{ 'token_type' => '' }, 'token_type', 'The authorization server answered without a token type.'],
        'a token type that is no string'   => [{ 'token_type' => ['Bearer'] }, 'token_type', 'The authorization server answered with an invalid token type.'],
        'an object as refresh token'       => [{ 'refresh_token' => { 'value' => 'refresh-1' } }, 'refresh_token', 'The authorization server answered with an invalid refresh token.'],
        'a scope that is no string'        => [{ 'scope' => %w[mail.read] }, 'scope', 'The authorization server answered with an invalid scope.'],
        'an expiry that is no number'      => [{ 'expires_in' => 'soon' }, 'expires_in', 'The authorization server answered with an invalid expiry.'],
        'an expiry that is no integer'     => [{ 'expires_in' => [3600] }, 'expires_in', 'The authorization server answered with an invalid expiry.'],
        'a negative expiry'                => [{ 'expires_in' => -1 }, 'expires_in', 'The authorization server answered with an invalid expiry.'],
        'a negative expiry as text'        => [{ 'expires_in' => '-1' }, 'expires_in', 'The authorization server answered with an invalid expiry.'],
        'credentials in an invalid expiry' => [{ 'expires_in' => { 'refresh_token' => 'refresh-1' } }, 'expires_in', 'The authorization server answered with an invalid expiry.'],
      }.each do |kind, (change, member, message)|
        it "fails on #{kind}, naming the member and keeping the answer out of the message" do
          stub_request(:post, token_endpoint).to_return(answer(token_answer.merge(change)))

          expect { token_request }.to raise_error(described_class::InvalidAnswerError, message) { |error|
            expect(error).to have_attributes(member:, status: 200, answer: token_answer.merge(change))
          }
        end
      end
    end

    context 'with a refusal' do
      [200, 400, 401, 499].each do |status|
        it "fails as refused on an OAuth error at HTTP #{status}, with the error and its description" do
          stub_request(:post, token_endpoint).to_return(answer({ 'error' => 'invalid_grant', 'error_description' => 'The refresh token expired.' }, status:))

          expect { token_request }.to raise_error(described_class::RefusedError, "The authorization server refused the request with HTTP #{status}.") { |error|
            expect(error).to have_attributes(status:, oauth_error: 'invalid_grant', oauth_error_description: 'The refresh token expired.', answer: { 'error' => 'invalid_grant', 'error_description' => 'The refresh token expired.' })
          }
        end
      end
    end

    context 'without a usable answer' do
      it 'names only the kind of a broken answer, never its bytes', :aggregate_failures do
        stub_request(:post, token_endpoint).to_raise(Net::HTTPBadResponse.new('wrong status line: "{\"access_token\":\"sk-made-up-token\"}"'))

        expect { token_request }.to raise_error(described_class::UnavailableError, 'The token request got no usable answer (Net::HTTPBadResponse).') { |error|
          expect(error.status).to eq(0)
        }
      end

      it 'fails as unavailable where no answer arrives' do
        stub_request(:post, token_endpoint).to_timeout

        expect { token_request }.to raise_error(described_class::UnavailableError) { |error| expect(error).to have_attributes(status: 0, oauth_error: nil, answer: nil) }
      end

      context 'with a redirect' do
        let(:location) { 'https://elsewhere.example.com/token' }

        before do
          stub_request(:post, token_endpoint).to_return(status: 302, headers: { 'Location' => location })
          stub_request(:any, %r{\Ahttps://elsewhere\.example\.com/})
        end

        it 'fails as unavailable and never sends the credentials again' do
          expect { token_request({ 'grant_type' => 'refresh_token', 'refresh_token' => 'refresh-0', 'client_secret' => 'secret-1' }) }
            .to raise_error(described_class::UnavailableError, 'The authorization server answered with a redirect, which a token request does not follow.') { |error| expect(error.status).to eq(0) }
          expect(a_request(:any, %r{\Ahttps://elsewhere\.example\.com/})).not_to have_been_made
        end

        it 'fails as unavailable where the caller asks to follow it' do
          expect { token_request(do_not_follow_redirects: false) }.to raise_error(described_class::UnavailableError, %r{redirect})
          expect(a_request(:any, %r{\Ahttps://elsewhere\.example\.com/})).not_to have_been_made
        end
      end

      [500, 502, 503].each do |status|
        it "fails as unavailable on HTTP #{status}, with the OAuth error where one is sent" do
          stub_request(:post, token_endpoint).to_return(answer({ 'error' => 'invalid_grant', 'error_description' => 'Try again.' }, status:), answer({}, status:))

          expect { token_request }.to raise_error(described_class::UnavailableError, "The authorization server answered with HTTP #{status}.") { |error|
            expect(error).to have_attributes(status:, oauth_error: 'invalid_grant', oauth_error_description: 'Try again.')
          }
          expect { token_request }.to raise_error(described_class::UnavailableError) { |error| expect(error).to have_attributes(status:, oauth_error: nil) }
        end
      end

      %w[server_error temporarily_unavailable].product([200, 400]).each do |oauth_error, status|
        it "fails as unavailable on #{oauth_error} at HTTP #{status}" do
          stub_request(:post, token_endpoint).to_return(answer({ 'error' => oauth_error }, status:))

          expect { token_request }.to raise_error(described_class::UnavailableError) { |error| expect(error).to have_attributes(status:, oauth_error:) }
        end
      end

      {
        'a page'                  => '<html>Bad gateway</html>',
        'an empty body'           => '',
        'a JSON array'            => [{ 'access_token' => 'access-1' }].to_json,
        'a JSON string'           => '"access-1"',
        'an invalid UTF-8 string' => "{\"access_token\": \"\xFF\"}".b,
      }.to_a.product([200, 400, 502]).each do |(kind, body), status|
        it "fails as unavailable on #{kind} at HTTP #{status}, keeping the body out of the message" do
          stub_request(:post, token_endpoint).to_return(status:, body:)

          expect { token_request }.to raise_error(described_class::UnavailableError, "The authorization server answered with HTTP #{status} and no JSON object.") { |error|
            expect(error).to have_attributes(status:, oauth_error: nil, answer: nil)
          }
        end
      end

      it 'fails as unavailable on a JSON object without an error outside 2xx' do
        stub_request(:post, token_endpoint).to_return(answer(token_answer, status: 400))

        expect { token_request }.to raise_error(described_class::UnavailableError, 'The authorization server answered with HTTP 400.') { |error|
          expect(error).to have_attributes(status: 400, oauth_error: nil)
          expect(error.message).not_to include('access-1')
        }
      end
    end
  end
end
