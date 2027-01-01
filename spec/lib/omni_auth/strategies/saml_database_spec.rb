# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe OmniAuth::Strategies::SamlDatabase, :aggregate_failures do
  describe '.apply_security_settings' do
    let(:private_key) { OpenSSL::PKey::RSA.new(2048) }
    let(:certificate) do
      cert = OpenSSL::X509::Certificate.new
      cert.version = 2
      cert.serial = 1
      cert.subject = OpenSSL::X509::Name.parse('/CN=zammad.example.com')
      cert.issuer = cert.subject
      cert.public_key = private_key.public_key
      cert.not_before = Time.zone.now
      cert.not_after = Time.zone.now + 1.day
      cert.sign(private_key, OpenSSL::Digest.new('SHA256'))
      cert.to_pem
    end

    def security_settings(security)
      settings = {
        security:        security,
        private_key:     private_key.to_pem,
        certificate:     certificate,
      }
      described_class.send(:apply_security_settings, settings)
      settings[:security]
    end

    it 'signs logout responses when security is set to sign' do
      expect(security_settings('sign')).to include(
        authn_requests_signed:   true,
        logout_requests_signed:  true,
        logout_responses_signed: true,
      )
    end

    it 'does not sign logout responses when security is set to encrypt' do
      expect(security_settings('encrypt')).to include(
        authn_requests_signed:   false,
        logout_requests_signed:  false,
        logout_responses_signed: false,
      )
    end
  end
end
