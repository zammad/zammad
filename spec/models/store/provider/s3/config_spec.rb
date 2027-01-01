# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'aws-sdk-s3'

RSpec.describe Store::Provider::S3::Config do
  describe '.apply' do
    before do
      allow(Aws).to receive(:config).and_return({})
    end

    it 'leaves credential resolution to the SDK when both keys are omitted' do
      allow(described_class).to receive(:settings).and_return(bucket: 'attachments', region: 'eu-west-1')

      described_class.apply

      expect(Aws.config).to eq(region: 'eu-west-1')
    end

    it 'uses explicitly configured credentials' do
      allow(described_class).to receive(:settings).and_return(access_key_id: 'key', secret_access_key: 'secret')

      described_class.apply

      expect(Aws.config[:credentials]).to have_attributes(access_key_id: 'key', secret_access_key: 'secret')
    end

    it 'does not fall back to SDK credentials for an incomplete key pair' do
      allow(described_class).to receive(:settings).and_return(access_key_id: 'key')

      described_class.apply

      expect(Aws.config[:credentials]).to be_a(Aws::Credentials)
    end
  end
end
