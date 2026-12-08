# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Turns HTML into the compact text an AI model translates, and the model's answer back into HTML.
#
# The model sees text only: every section starts with a {s1} line, line breaks are kept, bold,
# italic, strikethrough and underline are Markdown, a link is a reference link [text][1], and every
# other element around text is a numbered pair {1}...{/1}. Content the model must not touch, like
# images or code, is a single {1/}. Elements and attributes stay here and are restored from the
# original, so they never pass through the model.
#
# A section that cannot be rebuilt is rendered as plain prose with its links and protected content,
# the other sections keep their formatting. An answer whose sections cannot be told apart, or that
# lacks the text of one, is rendered as plain prose as a whole with the resources of the original
# (see Fallback), so the result never mixes original sections into the translation.
class ContentTranslation::Html
  class InvalidTranslation < StandardError; end

  class TransformationError < StandardError
    def initialize
      super(__('The response could not be processed.'))
    end
  end

  BLOCK_ELEMENTS = %w[
    address article aside blockquote body caption center dd details dialog div dl dt fieldset figcaption figure
    footer form h1 h2 h3 h4 h5 h6 header hr html li main nav ol p pre section summary table tbody td tfoot th
    thead tr ul
  ].freeze

  PROTECTED_ELEMENTS = %w[code pre kbd samp var script style svg math iframe object].freeze

  # Also where the model put the marker on the line of its text.
  SECTION_MARKER = %r{\A[[:blank:]]*\{[[:blank:]]*(s[1-9]\d*)[[:blank:]]*\}[[:blank:]]*(.*)\z}

  # Models replace the number of a marker on its own line with stray tokens, like {s 대해서 4} or
  # {salli}. Such a marker keeps a number that survived and otherwise takes the next one; the order
  # check after the split still applies. Without a capture group, so Fallback can split on it.
  DAMAGED_SECTION_MARKER_TOKEN = %r{\{[[:blank:]]*s[^{}\n\d]{1,16}\d*[[:blank:]]*\}}
  DAMAGED_SECTION_MARKER = %r{\A[[:blank:]]*#{DAMAGED_SECTION_MARKER_TOKEN}[[:blank:]]*\z}

  attr_reader :fragment, :sections, :text_sections, :translated_texts

  def self.protected?(node)
    PROTECTED_ELEMENTS.include?(node.name) || node['translate']&.casecmp?('no')
  end

  # @param texts [Hash{Symbol => String}] plain texts translated along with the content, each a
  #   section of its own behind it; #translated_texts has their translations
  def initialize(content, texts: {})
    guard do
      @fragment = ScrubHtml.new(content.to_s, []).scrub!
      fragment.xpath('.//comment()').each(&:remove)
      fragment.css('span').each { |span| merge_following_spans(span) }
      @sections         = []
      @translated_texts = {}
      extract(fragment)
      @text_sections = texts.transform_values { |text| add_text_section(text) }.compact
    end
  end

  # @return [Boolean] whether the content has text to translate, beside the texts behind it
  def content?
    sections.size > text_sections.size
  end

  def to_s
    sections.map { |section| "{#{section.id}}\n#{section.text}" }.join("\n")
  end

  # Can only be called once, it rebuilds the original document.
  #
  # @param response [String] the model's answer to #to_s
  # @return [String, NilClass] the translated HTML, nil if there is nothing usable in the answer
  def translate(response)
    guard do
      restored = restore(response)

      if !restored
        Rails.logger.info("#{self.class.name}: the answer cannot be rebuilt, it is rendered with simplified formatting.")
        next fallback(response)
      end

      sections.zip(restored).each do |section, translation|
        name = text_sections.key(section)
        next section.replace(translation) if !name

        translated_texts[name] = plain_text(translation)
      end
      fragment.to_html
    end
  end

  private

  def add_text_section(text)
    section = Section.new("s#{sections.size + 1}", [fragment.document.create_text_node(text)])
    return if !section.translatable?

    sections << section
    section
  end

  # The texts behind the content are told apart from it by their first marker. Without that marker
  # nothing says where the content ends, so all of the answer is rendered as content.
  def fallback(response)
    return simplified(response) if text_sections.empty? || !response.is_a?(String)

    # At the start of a line, and the last one: such a marker inside the content is its text.
    texts_start = content? ? response.rindex(%r{^[[:blank:]]*\{[[:blank:]]*#{text_sections.values.first.id}[[:blank:]]*\}}) : 0
    return simplified(response) if !texts_start

    translate_texts(response[texts_start..])

    # Content without text has nothing to translate and stays as it is.
    content? ? simplified(response[0...texts_start], sections.size - text_sections.size) : fragment.to_html
  end

  def translate_texts(response)
    texts = Fallback.texts(response, sections: text_sections.size)

    @translated_texts = text_sections.keys.zip(texts.map(&:squish)).to_h if texts.size == text_sections.size
  end

  def simplified(response, count = sections.size)
    Fallback.new(response, fragment, sections: count).render
  end

  # A text has no formatting to rebuild, so whatever the model added to it is dropped.
  def plain_text(translation)
    Fallback.texts(translation).join(' ').squish
  end

  # Keeps a failure of the transformation apart from a failure of the provider.
  def guard
    yield
  rescue => e
    Rails.logger.error("#{self.class.name}: #{e.class}: #{e.message}")
    raise TransformationError
  end

  def restore(response)
    texts = split(response)
    return if !texts

    restored = sections.zip(texts).map { |section, text| text_sections.value?(section) ? text : section.restore(text) || simplify(section, text) }
    restored if restored.all?
  end

  def simplify(section, text)
    Rails.logger.info("#{self.class.name}: section #{section.id} cannot be rebuilt, it is rendered with simplified formatting.")

    section.simplify(text)
  end

  # A missing, repeated or reordered section marker makes the assignment of the text to the original
  # sections a guess. A line like {status} can be text whose backslash the model dropped, so it only
  # counts as a damaged marker when the answer is short of a marker without it.
  def split(response)
    return if !response.is_a?(String)

    split_at_markers(response, damaged: false) || split_at_markers(response, damaged: true)
  end

  def split_at_markers(response, damaged:)
    ids   = []
    texts = []

    response.each_line(chomp: true) do |line|
      if (match = line.match(SECTION_MARKER))
        ids << match[1]
        texts << [match[2]].compact_blank
      elsif damaged && line.match?(DAMAGED_SECTION_MARKER)
        ids << "s#{line[%r{(\d+)[[:blank:]]*\}}, 1] || (ids.last.to_s.delete('s').to_i + 1)}"
        texts << []
      elsif texts.any?
        texts.last << line
      elsif line.present?
        return nil
      end
    end

    return if ids != sections.map(&:id)

    texts.map { |lines| lines.join("\n").strip }
  end

  # Word splits paragraphs into runs of identical spans. A marker per run would cut the sentences
  # into fragments the model translates one by one.
  def merge_following_spans(span)
    loop do
      space     = span.next_sibling if span.next_sibling&.text? && span.next_sibling.content.match?(%r{\A[[:space:]]*\z})
      following = space ? space.next_sibling : span.next_sibling
      break if following&.name != 'span' || following.attributes.transform_values(&:value) != span.attributes.transform_values(&:value)

      span.add_child(space) if space
      span.add_child(following.children)
      following.unlink
    end
  end

  def extract(parent)
    run = []

    parent.children.each do |node|
      if boundary?(node)
        add_section(run)
        run = []
        extract(node) if !self.class.protected?(node)
      else
        run << node
      end
    end

    add_section(run)
  end

  def boundary?(node)
    return false if !node.element?
    return true if BLOCK_ELEMENTS.include?(node.name)
    return false if self.class.protected?(node)

    node.element_children.any? { |child| boundary?(child) }
  end

  def add_section(nodes)
    nodes = trim(nodes)

    # An element around the whole section leaves the model no boundary to place, so it stays here.
    return add_section(nodes.first.children.to_a) if nodes.one? && wrapper?(nodes.first)

    section = Section.new("s#{sections.size + 1}", nodes)
    sections << section if section.translatable?
  end

  def trim(nodes)
    nodes = nodes.drop_while { |node| insignificant?(node) }
    nodes.reverse.drop_while { |node| insignificant?(node) }.reverse
  end

  def insignificant?(node)
    node.name == 'br' || (node.text? && node.content.match?(%r{\A[[:space:]]*\z}))
  end

  def wrapper?(node)
    node.element? && node.children.any? && !self.class.protected?(node)
  end
end
