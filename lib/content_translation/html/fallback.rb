# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# The translation with simplified formatting, for an answer that cannot be rebuilt into the
# original: the translated text as plain prose, followed by the links, images and protected content
# of the original, which the prose no longer carries.
class ContentTranslation::Html::Fallback
  MARKER     = %r{(?<!\\)\{[[:space:]]*(?:/?[1-9]\d*|[1-9]\d*/)[[:space:]]*\}}
  LINK_CLOSE = ContentTranslation::Html::Markdown::LINK_CLOSE
  FORMATTING = %r{\\([[:punct:]])|\*+|~~|#{ContentTranslation::Html::Markdown::UNDERLINE}|#{ContentTranslation::Html::Markdown::UNDERLINE_MARKER}|#{LINK_CLOSE}|\[(?=(?:\\.|[^\[\]\\])*#{LINK_CLOSE})}

  # Also where the model put the marker on the line of its text.
  SECTION = %r{[[:blank:]]*(?<!\\)\{[[:blank:]]*s[1-9]\d*[[:blank:]]*\}[[:blank:]]*\n?}

  # A marker the model damaged like the reader allows.
  DAMAGED_SECTION = %r{^[[:blank:]]*#{ContentTranslation::Html::DAMAGED_SECTION_MARKER_TOKEN}[[:blank:]]*(?:\n|\z)}

  # A line like {status} can be text whose backslash the model dropped, so it only counts as a
  # damaged marker when the answer is short of a marker without it.
  #
  # @param sections [Integer, NilClass] how many sections the answer has to have, if known
  # @return [Array<String>] the text of every section of an answer, without markers and formatting
  def self.texts(response, sections: nil)
    damaged = sections.nil? || response.scan(SECTION).size < sections

    response.split(damaged ? Regexp.union(SECTION, DAMAGED_SECTION) : SECTION).filter_map do |section|
      section_text = text(section)

      section_text if section_text.delete('*').present?
    end
  end

  # @return [String] the text of one section, without markers and formatting
  def self.text(section)
    plain(section.gsub(MARKER, '')).strip
  end

  # Formatting is dropped, asterisks and brackets that are not formatting stay. A stray brace leaves
  # the text unreadable for the scanner, so then everything that looks like formatting goes.
  def self.plain(text)
    ContentTranslation::Html::Markdown.tokens(text).filter_map do |type, value|
      next "\n" if type == :break

      value if type == :text
    end.join
  rescue ContentTranslation::Html::InvalidTranslation
    text.gsub(FORMATTING) { Regexp.last_match(1).to_s }
  end
  private_class_method :plain

  # @return [Array<String>] the links, images and protected content among the elements, as HTML
  def self.resources(elements)
    elements.filter_map { |node| resource(node) }.uniq
  end

  def self.resource(node)
    if node.name == 'a' && node['href']
      href = ERB::Util.html_escape(node['href'])
      "<a href=\"#{href}\">#{href}</a>"
    elsif node.name == 'img' || outermost_protected?(node)
      node.to_html
    end
  end

  def self.outermost_protected?(node)
    ContentTranslation::Html.protected?(node) &&
      node.ancestors.none? { |ancestor| ancestor.element? && ContentTranslation::Html.protected?(ancestor) }
  end
  private_class_method :resource, :outermost_protected?

  def initialize(response, fragment, sections: nil)
    @response = response
    @fragment = fragment
    @sections = sections
  end

  # @return [String, NilClass] nil if there is no text in the answer
  def render
    return if !@response.is_a?(String)

    paragraphs = self.class.texts(@response, sections: @sections).map { |text| prose(text) }
    return if paragraphs.empty?

    (paragraphs.map { |paragraph| "<div>#{paragraph}</div>" } + resources).join
  end

  private

  def prose(text)
    text.lines(chomp: true).map { |line| ERB::Util.html_escape(line) }.join('<br>')
  end

  def resources
    self.class.resources(@fragment.css('*')).map { |resource| "<div>#{resource}</div>" }
  end
end
