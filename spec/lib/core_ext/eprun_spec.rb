# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Eprun do
  # A thread started from a fiber without storage inherits nothing, like a
  # thread of the web server that did not load the gem itself.
  def in_unrelated_thread(&)
    Fiber.new(storage: {}) { Thread.new(&).value }.resume
  end

  it 'normalizes in a thread that did not load the gem' do
    expect(in_unrelated_thread { described_class.normalize('Äpfel', :nfd) }).to eq('Äpfel'.unicode_normalize(:nfd))
  end

  it 'lets TwitterCldr collate in a thread that did not load the gem' do
    expect(in_unrelated_thread { TwitterCldr::Collation::Collator.new(:de).compare('Rot', 'Blau') }).to eq(1)
  end

  it 'keeps a version that was set for the thread' do
    version = in_unrelated_thread do
      described_class.with_version('15.1.0') { described_class.current_version.string }
    end

    expect(version).to eq('v15.1.0')
  end
end
