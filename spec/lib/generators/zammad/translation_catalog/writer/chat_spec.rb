# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Zammad::TranslationCatalog::Writer::Chat do
  subject(:writer) { described_class.new(options: {}) }

  describe 'the catalog of a language for the new widget' do
    let(:content) { writer.send(:widget_locale, 'pt-br', translations) }
    let(:translations) do
      {
        'Send'                           => 'Enviar',
        '<strong>Chat</strong> with us!' => '<strong>Converse</strong> "conosco"!',
        'Connecting'                     => '',
      }
    end

    it 'is a script that adds the language to the catalogs of the page' do
      expect(content).to start_with('(window.ZammadChatTranslations=window.ZammadChatTranslations||{})["pt-br"]={').and end_with("};\n")
    end

    # A website must not get markup from a translation into its script.
    it 'holds the translations as JSON, sorted and without the missing ones', :aggregate_failures do
      catalog = JSON.parse(content[%r{=(\{.*\});\n\z}, 1])

      expect(catalog.to_a).to eq([
                                   ['<strong>Chat</strong> with us!', '<strong>Converse</strong> "conosco"!'],
                                   %w[Send Enviar],
                                 ])
      expect(content).not_to include('<')
    end
  end

  describe 'the catalogs of the new widget on disk' do
    let(:path)      { 'tmp/chat_widget_locales_spec' }
    let(:directory) { Rails.root.join(path) }

    before do
      stub_const("#{described_class}::WIDGET_LOCALES_PATH", path)
      allow(writer).to receive(:puts)

      directory.mkpath
      directory.join('de.js').write('outdated')
      directory.join('xx.js').write('of a language that is gone')
      directory.join('README.md').write('not a catalog')

      writer.send(:write_widget_locales, { 'de' => { 'Send' => 'Senden' }, 'pt-br' => { 'Send' => 'Enviar' } })
    end

    after { directory.rmtree }

    it 'are written anew, and only those of a language without translations are removed' do
      expect(directory.children.to_h { |file| [file.basename.to_s, file.read] }).to eq(
        'de.js'     => %((window.ZammadChatTranslations=window.ZammadChatTranslations||{})["de"]={"Send":"Senden"};\n),
        'pt-br.js'  => %((window.ZammadChatTranslations=window.ZammadChatTranslations||{})["pt-br"]={"Send":"Enviar"};\n),
        'README.md' => 'not a catalog',
      )
    end
  end

  describe 'the strings of each widget' do
    let(:extracted_strings) do
      Zammad::TranslationCatalog::ExtractedStrings.new.tap do |strings|
        strings << Zammad::TranslationCatalog::ExtractedString.new(string: 'Send', references: ['public/assets/chat/views/chat.eco:25', 'app/frontend/apps/chat-widget/ZammadChat.ts:232'])
        strings << Zammad::TranslationCatalog::ExtractedString.new(string: 'Online', references: ['public/assets/chat/chat.coffee:1584'])
        strings << Zammad::TranslationCatalog::ExtractedString.new(string: 'Save', references: ['app/frontend/apps/desktop/pages/Example.vue:1'])
      end
    end

    it 'go by where they are used', :aggregate_failures do
      expect(writer.send(:source_strings, extracted_strings, described_class::OLD_WIDGET_PATH)).to eq(%w[Online Send])
      expect(writer.send(:source_strings, extracted_strings, described_class::WIDGET_PATH)).to eq(%w[Send])
    end
  end
end
