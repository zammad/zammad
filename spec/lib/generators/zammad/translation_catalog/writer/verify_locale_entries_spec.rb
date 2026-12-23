# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Zammad::TranslationCatalog::Writer::VerifyLocaleEntries do
  subject(:writer) { described_class.new(options: {}) }

  describe 'warning about a language file without a locale' do
    let(:translated_count) { 1 }

    before do
      strings = Array.new(4) { |i| Struct.new(:translation).new(i < translated_count ? 'translated' : '') }
      allow(writer).to receive(:languages).and_return(%w[xx])
      allow(Translation).to receive(:cached_strings_for_locale).with('xx').and_return(strings.index_by(&:object_id))
    end

    context 'when the language is translated partially, over the threshold' do
      it 'warns' do
        expect { writer.send(:missing_locale_entries?) }.to output("Warning: language 'xx' is 25 % translated, but has no locale yet.\n").to_stderr
      end
    end

    context 'when the language is translated below the threshold' do
      let(:translated_count) { 0 }

      it 'does not warn' do
        expect { writer.send(:missing_locale_entries?) }.not_to output.to_stderr
      end
    end
  end
end
