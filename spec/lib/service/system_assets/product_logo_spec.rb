# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::SystemAssets::ProductLogo do
  let(:base64) { 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAAHElEQVQI12P4//8/w38GIAXDIBKE0DHxgljNBAAO9TXL0Y4OHwAAAABJRU5ErkJggg==' }
  let(:data)   { Rails.root.join('test/data/image/1000x1000.png').binread }

  let(:raw_logo) do
    create(:store,
           object:      'System::Logo',
           o_id:        described_class::PRODUCT_LOGO_RAW,
           data:        'example_raw',
           filename:    'logo_raw',
           preferences: { 'Content-Type' => 'image/png' })
  end

  let(:resized_logo) do
    create(:store,
           object:      'System::Logo',
           o_id:        described_class::PRODUCT_LOGO_RESIZED,
           data:        'example',
           filename:    'logo',
           preferences: { 'Content-Type' => 'image/png' })
  end

  describe '.sendable_asset' do
    it 'returns default logo' do
      expect(described_class.sendable_asset)
        .to have_attributes(
          content:  be_present,
          filename: 'logo.svg',
          type:     'image/svg+xml'
        )
    end

    it 'returns custom logo when present' do
      raw_logo

      expect(described_class.sendable_asset)
        .to have_attributes(
          content:  'example_raw',
          filename: 'logo_raw',
          type:     'image/png'
        )
    end

    it 'returns custom resized logo when present' do
      raw_logo
      resized_logo

      expect(described_class.sendable_asset)
        .to have_attributes(
          content:  'example',
          filename: 'logo',
          type:     'image/png'
        )
    end
  end

  describe '.store_logo' do
    before do
      raw_logo
      resized_logo

      described_class.store_logo(preprocessed)
    end

    let(:preprocessed) { ImageHelper.data_url_attributes base64 }

    it 'sets resized logos to empty' do
      expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED))
        .to be_blank
    end

    it 'stores raw logo' do
      stored = Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first

      expect(stored.content).to eq preprocessed[:content]
    end
  end

  describe '.store', aggregate_failures: true do
    it 'returns timestamp' do
      freeze_time

      expect(described_class.store(data)).to eq(Time.current.to_i)
    end

    it 'returns nil if given invalid data' do
      expect(described_class.store('invalid string')).to be_nil
    end

    it 'stores original logo' do
      described_class.store(data)

      Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)

      expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)).to be_present
    end

    it 'stores resized logo' do
      described_class.store(nil, data)

      Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)

      expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)).to be_present
      expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)).to be_blank
    end

    it 'resized original logo and stores as resized' do
      described_class.store(data)

      stored = Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED).first

      expect(Rszr::Image.load_data(stored.content))
        .to have_attributes(width: 100, height: 100)
    end

    context 'with more pixels than the limit' do
      before do
        stub_const('Store::RESIZE_PIXELS_MAX', 999_999)
        allow(Rszr::Image).to receive(:load_data).and_call_original
      end

      it 'does not store the original logo' do
        expect(described_class.store(data)).to be_nil
        expect(Rszr::Image).not_to have_received(:load_data)
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)).to be_blank
      end

      it 'does not store the resized logo' do
        expect(described_class.store(nil, data)).to be_nil
        expect(Rszr::Image).not_to have_received(:load_data)
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)).to be_blank
      end

      it 'keeps the existing logos' do
        raw_logo
        resized_logo

        expect { described_class.store(data) }
          .to not_change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first.id }
          .and not_change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED).first.id }
      end
    end

    context 'with a resized logo above the limit' do
      let(:resized) { Rails.root.join('test/data/image/4000x1.jpg').binread }

      before do
        stub_const('Store::RESIZE_PIXELS_MAX', 3_999)
        allow(Rszr::Image).to receive(:load_data).and_call_original
      end

      it 'does not store any logo' do
        expect(described_class.store(Rails.root.join('test/data/image/1x1.png').binread, resized)).to be_nil
        expect(Rszr::Image).not_to have_received(:load_data)
      end
    end

    context 'with content which is not an image' do
      let(:data) { "%PDF-1.4\n" }

      before { allow(Rszr::Image).to receive(:load_data).and_call_original }

      it 'does not store the logo' do
        expect(described_class.store(data)).to be_nil
        expect(Rszr::Image).not_to have_received(:load_data)
      end
    end

    context 'with unreadable content in a supported format' do
      let(:data) { "\x89PNG\r\n\x1a\n".b + ('0' * 64) }

      it 'does not store the logo' do
        expect(described_class.store(data)).to be_nil
      end
    end

    context 'with GIF logo' do
      let(:gif) { Base64.decode64('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7') }

      before { allow(Rszr::Image).to receive(:load_data).and_call_original }

      it 'stores the logo as it is', :aggregate_failures do
        expect(described_class.store(gif)).to be_present

        stored = Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first

        expect(stored).to have_attributes(content: gif, preferences: include('Content-Type' => 'image/gif'))
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)).to be_blank
        expect(Rszr::Image).not_to have_received(:load_data)
      end

      it 'stores a given resized logo next to it' do
        described_class.store(gif, data)

        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED).first)
          .to have_attributes(content: data, preferences: include('Content-Type' => 'image/png'))
      end
    end

    context 'with an image type which is not kept' do
      let(:tiff) { "II*\x00".b + ("\x00".b * 64) }

      before do
        raw_logo
        resized_logo
        allow(Rszr::Image).to receive(:load_data).and_call_original
      end

      it 'does not store the logo and keeps the existing logos', :aggregate_failures do
        expect { expect(described_class.store(tiff)).to be_nil }
          .to not_change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first.id }
          .and not_change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED).first.id }
        expect(Rszr::Image).not_to have_received(:load_data)
      end
    end

    context 'with WebP logo' do
      let(:webp) { "RIFF\x24\x00\x00\x00WEBPVP8 ".b + ("\x00".b * 24) }

      it 'stores the logo as it is' do
        described_class.store(webp)

        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first)
          .to have_attributes(content: webp, preferences: include('Content-Type' => 'image/webp'))
      end
    end

    context 'with SVG logo' do
      let(:data) { Rails.public_path.join('assets/images/icons/rss.svg').binread }

      it 'stores SVG logo' do
        described_class.store(data)

        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)).to be_present
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)).to be_blank
      end
    end

    context 'when logos exist beforehand' do
      before do
        raw_logo
        resized_logo
      end

      it 'stores both logos' do
        expect { described_class.store(data) }
          .to change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED).first.id }
          .and change { Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW).first.id }
      end

      it 'does not change logos if given content is invalid' do
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RAW)).to be_present
        expect(Store.list(object: 'System::Logo', o_id: described_class::PRODUCT_LOGO_RESIZED)).to be_present
      end
    end
  end
end
