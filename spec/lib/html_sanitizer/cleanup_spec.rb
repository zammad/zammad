# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe HtmlSanitizer::Cleanup do
  describe('#sanitize') do
    it 'cleans up string' do
      input  = '<a:z></a:z><div>asd<b><i></i></b></div><a:ž></a:ž><a:1></a:1>'
      target = '<div>asd</div>'

      expect(described_class.new.sanitize(input)).to eq target
    end

    it 'parses the HTML only until it no longer changes', :aggregate_failures do
      allow(ScrubHtml).to receive(:new).and_call_original

      expect(described_class.new.sanitize('<div>asd</div>')).to eq('<div>asd</div>')
      expect(ScrubHtml).to have_received(:new).once
    end
  end
end
