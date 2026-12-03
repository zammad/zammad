# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe GIFFrameSizes do
  subject(:sizes) { described_class.new(content) }

  describe '#max_pixels' do
    context 'with an animated GIF' do
      let(:content) { Rails.root.join('spec/fixtures/files/image/animated.gif').binread }

      it 'reads the canvas and every frame through their extensions' do
        expect(sizes.max_pixels).to eq(800)
      end
    end

    context 'with a first frame larger than the canvas behind a global color table' do
      let(:content) { declared_gif(1, 1, frames: [[0, 0, 40_000, 40_000]], global_color_table: true) }

      it 'skips the table and counts the frame' do
        expect(sizes.max_pixels).to eq(1_600_000_000)
      end
    end

    context 'with a first frame larger than the canvas behind an extension' do
      let(:content) { declared_gif(1, 1, frames: [[0, 0, 40_000, 40_000]], extension: true) }

      it 'skips the extension and counts the frame' do
        expect(sizes.max_pixels).to eq(1_600_000_000)
      end
    end

    context 'with a later frame that is larger than the canvas' do
      let(:content) { declared_gif(1, 1, frames: [[0, 0, 1, 1], [0, 0, 40_000, 40_000]]) }

      it 'counts that frame' do
        expect(sizes.max_pixels).to eq(1_600_000_000)
      end
    end

    context 'with frames that have color tables of their own' do
      let(:content) { declared_gif(1, 1, frames: [[0, 0, 1, 1], [0, 0, 40_000, 40_000]], local_color_table: true) }

      it 'skips the tables and counts the later frame' do
        expect(sizes.max_pixels).to eq(1_600_000_000)
      end
    end

    context 'with a frame placed off the canvas\'s corner' do
      let(:content) { declared_gif(10, 10, frames: [[30_000, 30_000, 10, 10]]) }

      it 'counts the frame from the corner' do
        expect(sizes.max_pixels).to eq(30_010 * 30_010)
      end
    end

    context 'with a GIF cut off after its canvas' do
      let(:content) { declared_gif(30_000, 30_000).byteslice(0, 13) }

      it 'counts the canvas' do
        expect(sizes.max_pixels).to eq(900_000_000)
      end
    end

    context 'with a GIF cut off inside a frame descriptor' do
      let(:content) { declared_gif(1, 1, frames: [[0, 0, 2, 2]]).byteslice(0, 18) }

      it 'counts what it could read' do
        expect(sizes.max_pixels).to eq(1)
      end
    end

    context 'with content that is no GIF' do
      let(:content) { "\x89PNG\r\n\x1A\n".b }

      it 'raises an error' do
        expect { sizes.max_pixels }.to raise_error(described_class::Error)
      end
    end

    context 'with a GIF signature only' do
      let(:content) { 'GIF89a'.b }

      it 'raises an error' do
        expect { sizes.max_pixels }.to raise_error(described_class::Error)
      end
    end
  end
end
