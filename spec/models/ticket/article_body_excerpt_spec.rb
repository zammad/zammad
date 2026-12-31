# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Ticket::Article, type: :model do
  describe '#body_excerpt' do
    def excerpt(body, content_type: 'text/html')
      described_class.new(body:, content_type:).body_excerpt
    end

    it 'indicates an image even when it is the only content', :aggregate_failures do
      preview = excerpt('<div><img src="cid:screenshot"></div>')

      expect(preview).to be_present
      expect(preview).not_to include('cid:screenshot')
      expect(preview).not_to include('<img')
    end

    it 'recognizes an image surrounded by whitespace and line breaks' do
      expect(excerpt('<p><br> <img src="cid:picture"> <br></p>')).to be_present
    end

    it 'keeps the existing text when it accompanies an image' do
      expect(excerpt('<p>See below.</p><img src="cid:screenshot">')).to eq('See below.')
    end

    it 'keeps empty HTML empty' do
      expect(excerpt('<div><br></div>')).to eq('')
    end

    it 'does not interpret plain text as an image' do
      expect(excerpt('<img>', content_type: 'text/plain')).to eq('<img>')
    end
  end
end
