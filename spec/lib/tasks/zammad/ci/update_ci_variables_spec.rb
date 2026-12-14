# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'zammad:ci:update_ci_variables' do # rubocop:disable RSpec/DescribeClass
  let(:task)      { Rake::Task['zammad:ci:update_ci_variables'] }
  let(:variables) { 'https://gitlab.example.com/api/v4/projects/42/variables' }
  let(:env) do
    {
      'MICROSOFT365_CLIENT_ID'       => '123',
      'MICROSOFT365_CLIENT_SECRET'   => '345',
      'MICROSOFT365_CLIENT_TENANT'   => 'tenant-1',
      'MICROSOFT365_REFRESH_TOKEN'   => 'refresh-old-1',
      'MICROSOFTGRAPH_REFRESH_TOKEN' => 'refresh-old-2',
      'CI_VARIABLE_UPDATE_TOKEN'     => 'update-token-1',
      'CI_API_V4_URL'                => 'https://gitlab.example.com/api/v4',
      'CI_PROJECT_ID'                => '42',
    }
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    env.each { |name, value| allow(ENV).to receive(:[]).with(name).and_return(value) }

    allow(ExternalCredential::Microsoft365).to receive(:refresh_token).and_return({ access_token: 'access-new-1', refresh_token: 'refresh-new-1' })
    allow(ExternalCredential::MicrosoftGraph).to receive(:refresh_token).and_return({ access_token: 'access-new-2', refresh_token: 'refresh-new-2' })
  end

  it 'stores the new refresh tokens and prints none of them', :aggregate_failures do
    stub_request(:put, %r{\A#{variables}/}).to_return(status: 200, body: { key: 'any', value: 'refresh-new-0' }.to_json)

    expect { task.execute }.not_to output(%r{refresh-|access-|update-token}).to_stdout

    expect(a_request(:put, "#{variables}/MICROSOFT365_REFRESH_TOKEN").with(body: { value: 'refresh-new-1' }, headers: { 'PRIVATE-TOKEN' => 'update-token-1' })).to have_been_made
    expect(a_request(:put, "#{variables}/MICROSOFTGRAPH_REFRESH_TOKEN").with(body: { value: 'refresh-new-2' })).to have_been_made
  end

  it 'fails on an answer without a new refresh token and prints none of its tokens', :aggregate_failures do
    allow(ExternalCredential::Microsoft365).to receive(:refresh_token).and_call_original
    stub_request(:post, 'https://login.microsoftonline.com/tenant-1/oauth2/v2.0/token')
      .to_return(status: 200, body: { access_token: 'access-new-1', id_token: 'id-new-1', token_type: 'Bearer', expires_in: 3600 }.to_json)

    expect { expect { task.execute }.to raise_error(RuntimeError, 'Error: a new MICROSOFT365_REFRESH_TOKEN could not be found.') }
      .not_to output(%r{access-|id-new|refresh-}).to_stdout
    expect(a_request(:put, %r{\A#{variables}/})).not_to have_been_made
  end

  it 'prints no token of a failed update', :aggregate_failures do
    stub_request(:put, %r{\A#{variables}/}).to_return(status: 400, body: { message: 'refused', value: 'refresh-new-1' }.to_json)

    expect { expect { task.execute }.to raise_error(RuntimeError, %r{\AError: the CI variable could not be updated}) }
      .not_to output(%r{refresh-|update-token}).to_stdout
  end

  it 'prints no token of a refused renewal', :aggregate_failures do
    leaked = 'eyJ0eXAiOiJKV1QifQ.eyJzdWIiOiJ1c2VyLTEyMzQ1In0.c2lnLTk4NzY1'
    allow(ExternalCredential::Microsoft365).to receive(:refresh_token).and_call_original
    stub_request(:post, 'https://login.microsoftonline.com/tenant-1/oauth2/v2.0/token')
      .to_return(status: 400, body: { error: 'invalid_grant', error_description: "AADSTS70000: The grant #{leaked} is invalid." }.to_json)

    expect { expect { task.execute }.to raise_error(RuntimeError, 'Request failed! ERROR: invalid_grant (AADSTS70000)') }
      .not_to output(%r{#{Regexp.escape(leaked)}|refresh-old}).to_stdout
  end

  it 'sends the refresh token and the update token to no other host on a redirect', :aggregate_failures do
    stub_request(:put, %r{\A#{variables}/}).to_return(status: 302, headers: { 'Location' => 'https://elsewhere.example.com/variables' })

    expect { task.execute }.to raise_error(RuntimeError, %r{\AError: the CI variable could not be updated})
    expect(a_request(:any, %r{\Ahttps://elsewhere\.example\.com/})).not_to have_been_made
  end
end
