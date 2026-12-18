# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Zammad::TranslationCatalog::Writer::Chat < Zammad::TranslationCatalog::Writer::Base

  optional true

  OLD_WIDGET_PATH     = 'public/assets/chat/'.freeze
  WIDGET_PATH         = 'app/frontend/apps/chat-widget/'.freeze
  WIDGET_LOCALES_PATH = 'public/assets/chat/locales'.freeze

  def write(extracted_strings)
    content = serialized(translation_map(extracted_strings, OLD_WIDGET_PATH))
    ['public/assets/chat/chat.coffee', 'public/assets/chat/chat-no-jquery.coffee'].each do |f|
      write_file(f, content)
    end

    write_widget_locales(translation_map(extracted_strings, WIDGET_PATH))
  end

  private

  # One script per language: the new widget loads the one it needs, from a website that cannot fetch
  #   a file of Zammad for lack of CORS headers. The build of the widget goes by the files it finds.
  def write_widget_locales(map)
    directory = Rails.root.join(WIDGET_LOCALES_PATH)
    directory.mkpath

    directory.glob('*.js').each do |file|
      next if map.key?(file.basename('.js').to_s)

      puts "Removing file #{file}." # rubocop:disable Rails/Output
      file.delete
    end

    map.each do |locale, translations|
      create_or_update_file("#{WIDGET_LOCALES_PATH}/#{locale}.js", widget_locale(locale, translations))
    end
  end

  def widget_locale(locale, translations)
    "(window.ZammadChatTranslations=window.ZammadChatTranslations||{})[#{locale.to_json}]=#{translations.compact_blank.sort.to_h.to_json};\n"
  end

  def write_file(file, content)
    target_file = Rails.root.join(file)
    before = target_file.read
    after = before.sub(%r{(# ZAMMAD_TRANSLATIONS_START\n).*(    # ZAMMAD_TRANSLATIONS_END)}m) do |_match|
      $1 + content + $2
    end
    return if before == after

    puts "Updating file #{target_file}." # rubocop:disable Rails/Output
    target_file.write(after)
  end

  def serialized(map)
    string = ''
    map.keys.sort.each do |locale|
      string += "      '#{locale}':\n"
      map[locale].keys.sort.each do |source|
        string += "        '#{escape_for_js(source)}': '#{escape_for_js(map[locale][source])}'\n"
      end
    end
    string
  end

  def translation_map(extracted_strings, path)
    sources = source_strings(extracted_strings, path)
    map = {}
    Locale.all.each do |locale|
      next if locale.locale.start_with?('en')

      trans = translations(sources, locale.locale)

      map[locale.alias.presence || locale.locale] = trans if trans.present?
    end
    map
  end

  def source_strings(extracted_strings, path)
    extracted_strings.sorted_values.select do |s|
      s.references.any? { |f| f.include?(path) }
    end.map(&:string)
  end

  def translations(sources, locale)
    string_map = Translation.cached_strings_for_locale(locale).slice(*sources).transform_values(&:translation)

    # Add strings that might be missing from translation file.
    (sources - string_map.keys).each do |missing_source|
      string_map[missing_source] = ''
    end

    return if string_map.values.count(&:blank?) > 3

    string_map
  end
end
