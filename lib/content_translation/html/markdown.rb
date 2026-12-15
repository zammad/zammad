# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Reads a translated section: bold, italic, strikethrough and underline Markdown, reference links,
# markers, line breaks and text. Only `**`, `*`, `~~`, `<u>…</u>` and `[…][1]` are formatting,
# everything else the model writes stays text.
class ContentTranslation::Html::Markdown
  MARKER     = %r{\{(?:/[1-9]\d*|[1-9]\d*/?)\}}
  LINK_CLOSE = %r{\][[:blank:]]*\[([1-9]\d*)\]}

  # Models write the tag with spaces or attributes, or as `<u/` right before the word.
  UNDERLINE = %r{<[[:blank:]]*(/)?[[:blank:]]*u(?:[[:blank:]][^<>\n]*)?>|<u/(?=[^>[:space:]])}i

  # Or like a marker, as `{u}` and `{/u}`.
  UNDERLINE_MARKER = %r{\{(/)?u\}}i

  # A run of asterisks, opening on its right and closing on its left side.
  Delimiter = Struct.new(:remaining, :opens, :closes, :opened, :closed)

  # @return [Array<Array>] `[type, value]` pairs of :text, :break, :open, :close, :marker_open,
  #   :marker_close and :placeholder
  def self.tokens(text)
    items = scan(text)
    match(items.grep(Delimiter))
    match_links(items)
    match_strikethrough(items)

    items.flat_map { |item| item.is_a?(Delimiter) ? delimiter_tokens(item) : [item] }
  end

  def self.scan(text)
    scanner = StringScanner.new(text)
    items   = []

    until scanner.eos?
      items << if scanner.scan(%r{\\([!-/:-@\[-`\{-~])})
                 [:text, scanner[1]]
               elsif scanner.scan(MARKER)
                 marker_token(scanner.matched)
               elsif scanner.scan(UNDERLINE_MARKER)
                 [scanner[1] ? :close : :open, 'u']
               elsif scanner.scan(%r{[{}]})
                 raise ContentTranslation::Html::InvalidTranslation
               elsif scanner.scan(%r{\*+})
                 delimiter(text, scanner)
               elsif scanner.scan(%r{\n})
                 [:break]
               else
                 formatting(scanner) || [:text, scanner.scan(%r{\\|[\]~<]|[^\\{}*\n\[\]~<]+})]
               end
    end

    items
  end

  def self.formatting(scanner)
    if scanner.scan(LINK_CLOSE)
      [:link_close, scanner[1]]
    elsif scanner.scan(%r{\[})
      [:link_open]
    elsif scanner.scan(%r{~~})
      [:strikethrough]
    elsif scanner.scan(UNDERLINE)
      [scanner[1] ? :close : :open, 'u']
    end
  end

  # Unlike CommonMark, a delimiter next to punctuation or a marker still counts, so the model can
  # place emphasis anywhere a word boundary allows it.
  def self.delimiter(text, scanner)
    start  = scanner.charpos - scanner.matched.length
    before = text[start - 1] if start.positive?
    after  = text[scanner.charpos]

    Delimiter.new(scanner.matched.length, !blank?(after), !blank?(before), [], [])
  end

  def self.blank?(character)
    character.nil? || character.match?(%r{[[:space:]]})
  end

  # Closes the innermost open emphasis first; two asterisks on both sides are bold, one is italic.
  # A run that could also open, like the one in `**read (*this*)**`, does not close a longer one.
  def self.match(delimiters)
    openers = []

    delimiters.each do |delimiter|
      while delimiter.closes && delimiter.remaining.positive? && (opener = openers.last) &&
            (!delimiter.opens || opener.remaining <= delimiter.remaining)
        used = [opener.remaining, delimiter.remaining].min >= 2 ? 2 : 1
        tag  = used == 2 ? 'strong' : 'em'

        opener.opened.unshift(tag)
        delimiter.closed << tag
        opener.remaining    -= used
        delimiter.remaining -= used

        openers.pop if opener.remaining.zero?
      end

      openers << delimiter if delimiter.opens && delimiter.remaining.positive?
    end
  end

  # A link is a marker pair written as Markdown reference link: `[text][1]`, the number names the
  # original link. A bracket that is not part of one is text.
  def self.match_links(items)
    openers = []

    items.each_with_index do |item, index|
      case item.first
      when :link_open
        openers << index
      when :link_close
        opener = openers.pop
        next items[index] = [:text, "][#{item.last}]"] if !opener

        items[opener] = [:marker_open, item.last]
        items[index]  = [:marker_close, item.last]
      end
    end

    openers.each { |index| items[index] = [:text, '['] }
  end

  # `~~` alternately opens and closes; an unclosed one is text.
  def self.match_strikethrough(items)
    indexes = items.each_index.select { |index| items[index] == [:strikethrough] }
    items[indexes.pop] = [:text, '~~'] if indexes.size.odd?

    indexes.each_slice(2) do |opener, closer|
      items[opener] = [:open, 's']
      items[closer] = [:close, 's']
    end
  end

  def self.delimiter_tokens(delimiter)
    [
      *delimiter.closed.map { |tag| [:close, tag] },
      *([[:text, '*' * delimiter.remaining]] if delimiter.remaining.positive?),
      *delimiter.opened.map { |tag| [:open, tag] },
    ]
  end

  def self.marker_token(marker)
    number = marker.delete('{}/')

    if marker.start_with?('{/')
      [:marker_close, number]
    elsif marker.end_with?('/}')
      [:placeholder, number]
    else
      [:marker_open, number]
    end
  end

  private_class_method :scan, :formatting, :delimiter, :blank?, :match, :match_links, :match_strikethrough, :delimiter_tokens, :marker_token
end
