# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe GIFFirstFrame do
  subject(:extract) { described_class.new(content).extract(pixels_max: 100) }

  let(:frame)       { [1, 1, 9, 9] }
  let(:first_frame) { declared_gif(10, 10, frames: [frame], global_color_table: true, local_color_table: true, extension: true) }

  context 'with an animated GIF' do
    let(:content) { declared_gif(10, 10, frames: [frame, frame], global_color_table: true, local_color_table: true, extension: true) }

    it 'keeps the color tables, extensions and image data for the first frame' do
      expect(extract).to eq(first_frame)
    end
  end

  context 'with an incomplete later frame' do
    let(:content) { first_frame.byteslice(0...-1) + "\x2C".b }

    it 'stops after the complete first frame' do
      expect(extract).to eq(first_frame)
    end
  end

  context 'with a first frame extending beyond the canvas' do
    let(:content) { declared_gif(10, 10, frames: [[2, 2, 9, 9]]) }

    it 'checks the extent from the canvas origin' do
      expect { extract }.to raise_error(described_class::OversizedError)
    end
  end

  context 'with a truncated first image descriptor' do
    let(:content) { declared_gif(1, 1, frames: [frame]).byteslice(0, 18) }

    it 'rejects the incomplete image' do
      expect { extract }.to raise_error(described_class::Error)
    end
  end
end
