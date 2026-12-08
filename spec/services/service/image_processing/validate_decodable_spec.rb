# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::ImageProcessing::ValidateDecodable do
  subject(:service) { described_class.new(content:, signatures:, pixels_max:) }

  let(:content)    { Rails.root.join('test/data/image/1000x1000.png').binread }
  let(:signatures) { ["\x89PNG".b] }
  let(:pixels_max) { 50_000_000 }

  describe '#execute' do
    it 'accepts an image with a listed signature' do
      expect(service.execute).to be(true)
    end

    context 'with a signature that is not listed' do
      let(:content) { Rails.root.join('test/data/image/4000x1.jpg').binread }

      it 'raises an error' do
        expect { service.execute }
          .to raise_error(described_class::UnsupportedFormatError, 'Content is not a resizable image.')
      end
    end

    context 'with content that is not an image' do
      let(:content) { 'some text' }

      it 'raises an error' do
        expect { service.execute }.to raise_error(described_class::UnsupportedFormatError)
      end
    end

    context 'without content' do
      let(:content) { nil }

      it 'raises an error' do
        expect { service.execute }.to raise_error(described_class::UnsupportedFormatError)
      end
    end

    context 'with a GIF image' do
      let(:content)    { Base64.decode64('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7') }
      let(:signatures) { ['GIF8'.b] }

      it 'accepts the image' do
        expect(service.execute).to be(true)
      end
    end

    context 'with a GIF that declares more pixels than accepted' do
      let(:signatures) { ['GIF8'.b] }

      before { allow(Rszr::Image).to receive(:load).and_call_original }

      {
        'on its canvas'      => [30_000, 30_000, []],
        'in its first frame' => [1, 1, [[0, 0, 30_000, 30_000]]],
      }.each do |where, (width, height, frames)|
        it "raises an error without loading it, when it declares them #{where}", :aggregate_failures do
          expect { described_class.execute(content: declared_gif(width, height, frames:), signatures:, pixels_max:) }
            .to raise_error(described_class::OversizedError, 'Image exceeds the maximum resizable pixel count.')
          expect(Rszr::Image).not_to have_received(:load)
        end
      end
    end

    context 'with an animated GIF' do
      let(:signatures)  { ['GIF8'.b] }
      let(:frames)      { [[0, 0, 1, 1], [0, 0, 2, 2]] }
      let(:content)     { declared_gif(2, 2, frames:, global_color_table: true) }
      let(:first_frame) { declared_gif(2, 2, frames: frames.take(1), global_color_table: true) }

      it 'reads dimensions and yields the same single-frame GIF', :aggregate_failures do
        allow(Rszr::Image).to receive(:load).and_wrap_original do |load, path, **options|
          expect(File.binread(path)).to eq(first_frame)
          load.call(path, **options)
        end

        expect(described_class.execute(content:, signatures:, pixels_max:) { |path| File.binread(path) }).to eq(first_frame)
        expect(Rszr::Image).to have_received(:load).once
      end
    end

    context 'with unterminated GIF frame data' do
      let(:signatures) { ['GIF8'.b] }
      let(:content)    { declared_gif(1, 1, frames: [[0, 0, 1, 1]])[0...-2] }

      before { allow(Rszr::Image).to receive(:load).and_call_original }

      it 'rejects the incomplete image before loading it', :aggregate_failures do
        expect { service.execute }.to raise_error(described_class::UnsupportedFormatError)
        expect(Rszr::Image).not_to have_received(:load)
      end
    end

    context 'with a GIF signature only' do
      let(:content)    { 'GIF89a'.b }
      let(:signatures) { ['GIF8'.b] }

      it 'raises an error' do
        expect { service.execute }.to raise_error(described_class::UnsupportedFormatError)
      end
    end

    context 'with more pixels than accepted' do
      let(:pixels_max) { 999_999 }

      before { allow(Rszr::Image).to receive(:load).and_call_original }

      it 'raises an error after reading the header only', :aggregate_failures do
        expect { service.execute }
          .to raise_error(described_class::OversizedError, 'Image exceeds the maximum resizable pixel count.')

        expect(Rszr::Image).to have_received(:load).with(kind_of(String), autorotate: false).once
      end
    end

    context 'with content without dimensions' do
      before do
        allow(Rszr::Image).to receive(:load).and_return(instance_double(Rszr::Image, width: 0, height: 0))
      end

      it 'raises an error' do
        expect { service.execute }.to raise_error(described_class::EmptyImageError)
      end
    end

    context 'with content which cannot be loaded' do
      before { allow(Rszr::Image).to receive(:load).and_raise(Rszr::LoadError) }

      it 'raises an error' do
        expect { service.execute }.to raise_error(an_instance_of(described_class::UnsupportedFormatError))
      end
    end

    context 'with a signature longer than four bytes' do
      let(:signatures) { ["\x89PNG\r\n\x1a\n".b] }

      it 'accepts the image' do
        expect(service.execute).to be(true)
      end
    end

    context 'with a block' do
      it 'yields a file holding the content and returns the result of the block', :aggregate_failures do
        path   = nil
        result = described_class.execute(content:, signatures:, pixels_max:) do |file_path|
          path = file_path

          File.binread(file_path)
        end

        expect(result).to eq(content)
        expect(File).not_to exist(path)
      end

      it 'removes the file when the block raises', :aggregate_failures do
        path = nil

        expect do
          described_class.execute(content:, signatures:, pixels_max:) do |file_path|
            path = file_path

            raise 'failed'
          end
        end.to raise_error('failed')
        expect(File).not_to exist(path)
      end

      it 'does not yield content it rejects', :aggregate_failures do
        yielded = false

        expect { described_class.execute(content: 'some text', signatures:, pixels_max:) { yielded = true } }
          .to raise_error(described_class::UnsupportedFormatError)
        expect(yielded).to be(false)
      end
    end
  end
end
