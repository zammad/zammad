# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The answers of the service itself are covered by spec/lib/service/geo_ip_spec.rb.
RSpec.describe Service::GeoIp::Zammad do
  let(:address)  { '198.51.100.7' }
  let(:response) { UserAgent::Result.new(success: true, code: 200, data: { 'country_code2' => 'DE' }) }

  before do
    Rails.cache.delete("zammadgeoip::#{address}")

    allow(UserAgent).to receive(:get).and_return(response)
  end

  it 'asks the service with the default timeouts of UserAgent' do
    described_class.location(address)

    expect(UserAgent).to have_received(:get).with(%r{\Ahttps://geo\.zammad\.com/lookup}, {}, { json: true, verify_ssl: true })
  end

  it 'asks the service within the given time' do
    described_class.location(address, timeout: 2)

    expect(UserAgent).to have_received(:get).with(anything, {}, { json: true, verify_ssl: true, open_timeout: 2, read_timeout: 2, total_timeout: 2 })
  end

  it 'answers with the country code under its usual key' do
    expect(described_class.location(address, timeout: 2)).to include('country_code' => 'DE')
  end

  context 'when the service does not answer' do
    let(:failure) { UserAgent::Result.new(success: false, code: 0, error: '#<Timeout::Error: execution expired>') }

    before do
      allow(UserAgent).to receive(:get).and_return(failure, response)
      allow(Rails.cache).to receive(:write).and_call_original
    end

    context 'with a lookup within a given time' do
      it 'answers with no location' do
        expect(described_class.location(address, timeout: 2)).to eq({})
      end

      it 'lets a lookup with the default timeouts ask again' do
        described_class.location(address, timeout: 2)

        expect(described_class.location(address)).to include('country_code' => 'DE')
      end

      it 'does not ask again within a given time' do
        2.times { described_class.location(address, timeout: 2) }

        expect(UserAgent).to have_received(:get).once
      end

      it 'answers a lookup within a given time with the location another lookup found meanwhile' do
        described_class.location(address, timeout: 2)
        described_class.location(address)

        expect(described_class.location(address, timeout: 2)).to include('country_code' => 'DE')
      end

      it 'keeps the failure for a few minutes only' do
        described_class.location(address, timeout: 2)

        expect(Rails.cache).to have_received(:write).once.with("zammadgeoip::timed_failure::#{address}", true, { expires_in: 5.minutes })
      end
    end

    context 'with a lookup with the default timeouts' do
      it 'keeps the failure for an hour' do
        described_class.location(address)

        expect(Rails.cache).to have_received(:write).once.with("zammadgeoip::#{address}", {}, { expires_in: 60.minutes })
      end

      it 'does not ask again, whatever the time of the next lookup' do
        described_class.location(address)
        described_class.location(address)
        described_class.location(address, timeout: 2)

        expect(UserAgent).to have_received(:get).once
      end
    end
  end
end
