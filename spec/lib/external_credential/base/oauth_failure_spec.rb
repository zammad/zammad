# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ExternalCredential::Base::OAuthFailure do
  let(:leaked)      { 'eyJ0eXAiOiJKV1QifQ.eyJzdWIiOiJ1c2VyLTEyMzQ1In0.c2lnLTk4NzY1' }
  let(:trace)       { '0000aaaa-11bb-22cc-33dd-444444eeeeee' }
  let(:correlation) { '5555ffff-66aa-77bb-88cc-999999dddddd' }

  # As Microsoft's identity platform sends it, with a made-up token in its words.
  let(:description) do
    "AADSTS70008: The provided authorization code or refresh token #{leaked} has expired due to inactivity. " \
      "Send a new interactive authorization request for this user and resource.\r\n" \
      "Trace ID: #{trace}\r\n" \
      "Correlation ID: #{correlation}\r\n" \
      'Timestamp: 2026-12-11 08:00:00Z'
  end

  def refusal(answer, status: 400)
    UserAgent::OAuthClient::RefusedError.new('refused', status:, answer:)
  end

  describe '.message' do
    it 'names the codes and identifiers of a multiline Microsoft description, and none of its words', :aggregate_failures do
      message = described_class.message(refusal({ 'error' => 'invalid_grant', 'error_description' => description }))

      expect(message).to eq("Request failed! ERROR: invalid_grant (AADSTS70008, Trace ID: #{trace}, Correlation ID: #{correlation}, Timestamp: 2026-12-11 08:00:00Z)")
      expect(message).not_to include(leaked)
    end

    it 'takes the identifiers from a description in one line' do
      expect(described_class.message(refusal({ 'error' => 'invalid_grant', 'error_description' => "AADSTS50173: The grant was revoked. Trace ID: #{trace} Correlation ID: #{correlation} Timestamp: 2026-12-11T08:00:00.1234567Z" })))
        .to eq("Request failed! ERROR: invalid_grant (AADSTS50173, Trace ID: #{trace}, Correlation ID: #{correlation}, Timestamp: 2026-12-11T08:00:00.1234567Z)")
    end

    {
      'AADSTS7000215' => ['invalid_client', 'Invalid client secret provided.'],
      'AADSTS7000222' => ['invalid_client', 'The provided client secret keys for app are expired.'],
    }.each do |aadsts, (code, words)|
      it "names the seven-digit code #{aadsts} with its trace ID", :aggregate_failures do
        sent    = { 'error' => code, 'error_description' => "#{aadsts}: #{words} #{leaked}\r\nTrace ID: #{trace}", 'error_codes' => [aadsts.delete_prefix('AADSTS').to_i] }
        failure = refusal(sent, status: 401)

        expect(described_class.message(failure)).to eq("Request failed! ERROR: #{code} (#{aadsts}, Trace ID: #{trace})")
        expect(described_class.logged_answer(failure, %w[error error_description error_codes]))
          .to eq('error' => code, 'error_description' => "#{aadsts}, Trace ID: #{trace}", 'error_codes' => [aadsts.delete_prefix('AADSTS').to_i])
      end
    end

    it 'withholds an AADSTS code of more than seven digits' do
      expect(described_class.message(refusal({ 'error' => 'invalid_client', 'error_description' => 'AADSTS12345678: Unknown.' })))
        .to eq('Request failed! ERROR: invalid_client ([withheld])')
    end

    it 'names a known code alone where the answer has no description' do
      expect(described_class.message(refusal({ 'error' => 'invalid_grant' }))).to eq('Request failed! ERROR: invalid_grant')
    end

    {
      'a description in words only'           => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Token has been expired or revoked.' } },
      'a short credential'                    => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Grant abc123 is unknown.' } },
      'a credential split into short runs'    => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Grant eyJ0eX AiOiJK V1QifQ is unknown.' } },
      'a credential without digits'           => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Grant abcdefghijklmnopqrstuvwxyzABCDEF is unknown.' } },
      'a credential shaped like a GUID'       => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Grant 0000aaaa-11bb-22cc-33dd-444444eeeeee is unknown.' } },
      'a token in the description'            => ->(token) { { 'error' => 'invalid_grant', 'error_description' => "Refresh token #{token} was revoked." } },
      'an unknown error code'                 => ->(token) { { 'error' => token, 'error_description' => 'Revoked.' } },
      'a description that is no text'         => ->(token) { { 'error' => 'invalid_grant', 'error_description' => { 'refresh_token' => token } } },
      'a GUID after a label that is no label' => ->(_token) { { 'error' => 'invalid_grant', 'error_description' => 'Secret Trace ID: 0000aaaa-11bb-22cc-33dd-444444eeeeeef' } },
    }.each do |name, answer|
      it "withholds #{name}", :aggregate_failures do
        sent    = answer.call(leaked)
        message = described_class.message(refusal(sent))

        expect(message).to match(%r{\ARequest failed! ERROR: (invalid_grant|\[withheld\]) \(\[withheld\]\)\z})
      end
    end
  end

  describe '.logged_answer' do
    let(:members) { %w[error error_description error_codes error_uri suberror timestamp trace_id correlation_id] }

    it 'keeps the checked identifiers and withholds every text', :aggregate_failures do
      answer = {
        'error'             => 'invalid_grant',
        'error_description' => description,
        'error_codes'       => [70_008],
        'error_uri'         => "https://login.example.com/error?code=70008&token=#{leaked}",
        'suberror'          => leaked,
        'timestamp'         => '2026-12-11 08:00:00Z',
        'trace_id'          => trace,
        'correlation_id'    => leaked,
        'access_token'      => leaked,
      }

      logged = described_class.logged_answer(refusal(answer), members)

      expect(logged).to eq(
        'error'             => 'invalid_grant',
        'error_description' => "AADSTS70008, Trace ID: #{trace}, Correlation ID: #{correlation}, Timestamp: 2026-12-11 08:00:00Z",
        'error_codes'       => [70_008],
        'error_uri'         => '[withheld]',
        'suberror'          => '[withheld]',
        'timestamp'         => '2026-12-11 08:00:00Z',
        'trace_id'          => trace,
        'correlation_id'    => correlation,
      )
      expect(logged.to_json).not_to include(leaked)
    end

    it 'withholds error codes that are no short list of numbers and a timestamp that is no time' do
      answer = { 'error' => 'invalid_grant', 'error_codes' => [70_008, 'abc123'], 'timestamp' => '2026-13-45 08:00:00Z' }

      expect(described_class.logged_answer(refusal(answer), members)).to eq('error' => 'invalid_grant', 'error_codes' => '[withheld]', 'timestamp' => '[withheld]')
    end

    it 'takes the timestamp its description names where its own is no time' do
      answer = { 'error' => 'invalid_grant', 'error_description' => description, 'timestamp' => '2026-13-11 08:00:00Z' }

      expect(described_class.logged_answer(refusal(answer), members)).to include('timestamp' => '2026-12-11 08:00:00Z')
    end
  end
end
