# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AI::PromptImage do
  subject(:prompt_image) { described_class.new(content) }

  let(:ocr_png) { Rails.root.join('spec/fixtures/files/image/ocr.png').binread }

  def encode(image, format)
    image.save_data(format:)
  end

  def decode(data)
    Rszr::Image.load_data(data)
  end

  # APP1 segment with an EXIF orientation of 6 (rotated 90° clockwise) and a GPS-like marker.
  def with_exif(jpeg)
    tiff    = "II*\x00\x08\x00\x00\x00\x01\x00\x12\x01\x03\x00\x01\x00\x00\x00\x06\x00\x00\x00\x00\x00\x00\x00".b
    payload = "Exif\x00\x00".b + tiff + 'GPS-SECRET-MARKER'.b
    app1    = "\xFF\xE1".b + [payload.bytesize + 2].pack('n') + payload

    jpeg.byteslice(0, 2) + app1 + jpeg.byteslice(2..)
  end

  describe 'supported formats' do
    {
      'PNG'  => ['png', 'image/png'],
      'JPEG' => ['jpeg', 'image/jpeg'],
      'TIFF' => ['tiff', 'image/png'],
      'BMP'  => ['bmp', 'image/png'],
      'WebP' => ['webp', 'image/png'],
    }.each do |name, (format, media_type)|
      context "with a #{name} image" do
        let(:content) do
          encode(Rszr::Image.load_data(ocr_png), format)
        rescue Rszr::SaveError
          skip "the installed imlib2 cannot write #{name}"
        end

        before { skip "the installed imlib2 cannot read #{name}" if !described_class.readable_format?(format) }

        it "sends it as #{media_type}", :aggregate_failures do
          expect(prompt_image.media_type).to eq(media_type)
          expect(decode(prompt_image.data).dimensions).to eq([1097, 258])
        end
      end
    end
  end

  describe 'a GIF' do
    let(:content) { Rails.root.join('spec/fixtures/files/image/animated.gif').binread }

    before { skip 'the installed imlib2 cannot read GIF' if !described_class.readable_format?('gif') }

    it 'sends the first frame of an animation as PNG', :aggregate_failures do
      expect(prompt_image.media_type).to eq('image/png')

      image = decode(prompt_image.data)
      pixel = image[5, 5]

      expect(image.dimensions).to eq([40, 20])
      expect([pixel.red, pixel.green, pixel.blue]).to eq([255, 255, 255])
    end

    context 'when it declares more pixels than are read' do
      let(:content) { declared_gif(30_000, 30_000) }

      before { allow(Rszr::Image).to receive(:load).and_call_original }

      it 'raises an error without loading it', :aggregate_failures do
        expect { prompt_image.data }.to raise_error(described_class::Error, 'Image exceeds the maximum resizable pixel count.')
        expect(Rszr::Image).not_to have_received(:load)
      end
    end
  end

  describe '.readable_mime_type?' do
    it 'accepts the supported image types, also with a stored upper-case type', :aggregate_failures do
      expect(described_class.readable_mime_type?('image/jpeg')).to be(true)
      expect(described_class.readable_mime_type?('IMAGE/PNG')).to be(true)
    end

    it 'accepts GIF where the installed imlib2 reads it' do
      expect(described_class.readable_mime_type?('image/gif')).to eq(described_class.readable_format?('gif'))
    end

    it 'rejects anything else', :aggregate_failures do
      expect(described_class.readable_mime_type?('application/pdf')).to be(false)
      expect(described_class.readable_mime_type?(nil)).to be(false)
    end

    context 'when the installed imlib2 cannot read an optional format' do
      before do
        described_class.remove_instance_variable(:@readable_formats) if described_class.instance_variable_defined?(:@readable_formats)
        allow(Rszr::Image).to receive(:load_data).and_raise(Rszr::LoadError)
      end

      after { described_class.remove_instance_variable(:@readable_formats) }

      it 'rejects it' do
        expect(described_class.readable_mime_type?('image/webp')).to be(false)
      end
    end
  end

  describe '.from_store' do
    let(:store) { create(:store, :image, data: ocr_png) }

    it 'reads a fresh copy of the file instead of the one the record keeps', :aggregate_failures do
      allow(store).to receive(:content).and_call_original

      expect(described_class.from_store(store).media_type).to eq('image/png')
      expect(store).not_to have_received(:content)
    end
  end

  describe 'type' do
    let(:content) { ocr_png }

    it 'follows the content, not the type the file was stored with' do
      expect(prompt_image.media_type).to eq('image/png')
    end

    it 'base64-encodes the prepared data' do
      expect(Base64.strict_decode64(prompt_image.base64)).to eq(prompt_image.data)
    end
  end

  describe 'metadata' do
    let(:content) { with_exif(encode(Rszr::Image.new(40, 20, background: Rszr::Color::White), 'jpeg')) }

    it 'drops it and keeps the orientation in the pixels', :aggregate_failures do
      expect(prompt_image.data).not_to include('GPS-SECRET-MARKER')
      expect(prompt_image.data).not_to include('Exif')
      expect(decode(prompt_image.data).dimensions).to eq([20, 40])
    end
  end

  describe 'size' do
    let(:content) { encode(Rszr::Image.new(width, height, background: Rszr::Color::White), 'png') }

    context 'with a wide image' do
      let(:width)  { 5_000 }
      let(:height) { 1_000 }

      it 'limits the width' do
        expect(decode(prompt_image.data).dimensions).to eq([2_000, 400])
      end
    end

    context 'with a tall image' do
      let(:width)  { 1_000 }
      let(:height) { 12_000 }

      it 'limits the longer side' do
        expect(decode(prompt_image.data).dimensions).to eq([667, 8_000])
      end
    end

    context 'with a small image' do
      let(:width)  { 100 }
      let(:height) { 50 }

      it 'does not enlarge it' do
        expect(decode(prompt_image.data).dimensions).to eq([100, 50])
      end
    end
  end

  describe 'when the PNG exceeds the byte limit' do
    # Opaque noise on top keeps the PNG over the limit, the bottom half stays transparent.
    let(:content) do
      image = Rszr::Image.new(40, 80, alpha: true)

      40.times do |x|
        40.times do |y|
          red, green, blue = Digest::MD5.digest("#{x}/#{y}").bytes
          image.rectangle!(Rszr::Color::RGBA.new(red, green, blue, 255), x, y, 1, 1)
        end
      end

      encode(image, 'png')
    end

    context 'when the JPEG fits' do
      before { stub_const("#{described_class}::MAX_BYTES", 4_000) }

      it 'sends it as JPEG with transparent pixels on white', :aggregate_failures do
        expect(prompt_image.media_type).to eq('image/jpeg')
        expect(decode(prompt_image.data).dimensions).to eq([40, 80])

        pixel = decode(prompt_image.data)[20, 70]

        expect([pixel.red, pixel.green, pixel.blue]).to all(be > 245)
      end
    end

    context 'when the JPEG exceeds it too' do
      before { stub_const("#{described_class}::MAX_BYTES", 1_500) }

      it 'scales it down until it fits', :aggregate_failures do
        expect(prompt_image.media_type).to eq('image/jpeg')
        expect(prompt_image.data.bytesize).to be <= 1_500
        expect(decode(prompt_image.data).width).to be < 40
      end
    end

    context 'when it does not fit even scaled down' do
      before { stub_const("#{described_class}::MAX_BYTES", 10) }

      it 'raises an error' do
        expect { prompt_image.data }.to raise_error(described_class::Error)
      end
    end
  end

  describe 'invalid content' do
    context 'with an unsupported format' do
      let(:content) { '%PDF-1.7'.b }

      it 'raises an error' do
        expect { prompt_image.data }.to raise_error(described_class::Error, %r{unsupported format})
      end
    end

    context 'with a broken image' do
      let(:content) { "\x89PNG\r\n\x1A\nbroken".b }

      it 'raises an error' do
        expect { prompt_image.data }.to raise_error(described_class::Error)
      end
    end

    context 'without dimensions' do
      let(:content) { ocr_png }

      before { allow(Rszr::Image).to receive(:load).and_return(instance_double(Rszr::Image, width: 0, height: 0)) }

      it 'raises an error' do
        expect { prompt_image.data }.to raise_error(described_class::Error)
      end
    end

    context 'with too many pixels' do
      let(:content) { encode(Rszr::Image.new(100, 100), 'png') }

      before { stub_const('Store::RESIZE_PIXELS_MAX', 9_999) }

      it 'raises an error' do
        expect { prompt_image.data }.to raise_error(described_class::Error, %r{maximum resizable pixel count})
      end
    end
  end
end
