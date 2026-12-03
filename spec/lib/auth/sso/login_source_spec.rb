# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Auth::Sso::LoginSource do
  let(:request) do
    ActionDispatch::Request.new(Rack::MockRequest.env_for('/auth/sso', 'REMOTE_USER' => 'variable', 'HTTP_REMOTE_USER' => 'remote', 'HTTP_X_FORWARDED_USER' => 'forwarded'))
  end

  describe '.logins' do
    it 'reads all sources for any in the order they had before the source could be selected' do
      expect(described_class.logins('any', request)).to eq(%w[variable remote forwarded])
    end

    it 'reads only the selected source' do
      expect(described_class.logins('x_forwarded_user_header', request)).to eq(['forwarded'])
    end

    it 'reads no source for an unknown identifier' do
      expect(described_class.logins('unknown', request)).to be_empty
    end
  end

  describe '.valid?' do
    it 'accepts any' do
      expect(described_class.valid?('any')).to be(true)
    end

    it 'accepts a known source' do
      expect(described_class.valid?('remote_user_header')).to be(true)
    end

    it 'rejects an unknown identifier' do
      expect(described_class.valid?('unknown')).to be(false)
    end
  end
end
