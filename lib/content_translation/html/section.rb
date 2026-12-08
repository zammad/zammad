# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# One run of inline content between block elements: its text for the model, and its translation
# rebuilt from the original nodes.
class ContentTranslation::Html::Section
  # The element restored tokens are added to, and the innermost marker around it.
  Frame = Struct.new(:node, :marker, :own)

  EMPHASIS = {
    'strong' => '**', 'b' => '**', 'em' => '*', 'i' => '*', 's' => '~~', 'del' => '~~', 'strike' => '~~', 'u' => %w[<u> </u>]
  }.freeze
  KINDS = {
    'strong' => :bold, 'b' => :bold, 'em' => :italic, 'i' => :italic,
    's' => :strikethrough, 'del' => :strikethrough, 'strike' => :strikethrough, 'u' => :underline
  }.freeze
  ESCAPED = %r{[\\*\{\}\[\]~]}

  # CSS white-space values that display line breaks of the text.
  PRESERVED_LINE_BREAKS = %w[pre pre-wrap pre-line break-spaces].freeze

  # Marker damage seen in model answers: whitespace or byte tokens inside, `{$1}` for `{/1}`, or
  # `/1}` without its opening brace. Escaped characters are matched first so they stay literal.
  DAMAGED_MARKER = %r{\\.|\{[^\{\}\n]{1,32}\}|(?<![\\\{])/([1-9]\d*)\}}

  attr_reader :id, :text

  def initialize(id, nodes)
    @id    = id
    @nodes = nodes

    encode_section(markdown: true)

    # Emphasis inside or next to the same kind can be ambiguous in Markdown. Such a section keeps
    # markers for it instead.
    encode_section(markdown: false) if translatable? && !emphasis_reads_back?
  end

  def translatable?
    @translatable
  end

  # Emphasis that crosses a marker has no place in the original, so the last attempt leaves the
  # emphasis of the section out: links and markers are worth more than bold.
  #
  # @return [Array<Nokogiri::XML::Node>, NilClass] nil if the translation cannot be rebuilt safely
  def restore(translation)
    repaired = repair(translation)

    build(translation) || build(repaired) || build_without_duplicate_close(repaired) || build(repaired, emphasis: false)
  end

  # The translation as plain prose, for a section that cannot be rebuilt. Content the model must not
  # touch stays where the model put it; the links and the content the prose lost follow the text.
  #
  # @return [Array<Nokogiri::XML::Node>, NilClass] nil if the translation has no text
  def simplify(translation)
    kept  = []
    nodes = plain_tokens(translation).filter_map { |type, value| plain_node(type, value, kept) }
    return if nodes.none? { |node| node.text? && node.content.match?(%r{[^[:space:]]}) }

    nodes + lost_resources(kept)
  end

  def replace(restored)
    [@leading, *restored, @trailing].each do |node|
      next if node == ''

      @nodes.first.add_previous_sibling(node.is_a?(String) ? document.create_text_node(node) : node)
    end
    @nodes.each(&:unlink)
  end

  private

  def encode_section(markdown:)
    @markdown     = markdown
    @markers      = {}
    @translatable = false

    encoded = encode(@nodes, nil)
    @text   = encoded.strip

    # A section can end next to inline content outside of it, e.g. before a block inside a <span>.
    @leading, @trailing = encoded.match(%r{\A([[:space:]]*).*?([[:space:]]*)\z}m).captures
  end

  def emphasis_reads_back?
    restored = build(@text)

    restored.present? && emphasis_of(restored) == emphasis_of(@nodes)
  end

  # Every visible character with the bold and italic it is displayed in.
  def emphasis_of(nodes, kinds = [])
    nodes.flat_map do |node|
      next node.content.gsub(%r{[[:space:]]}, '').chars.map { |character| [character, kinds] } if node.text?

      emphasis_of(node.children, KINDS.key?(node.name) ? (kinds | [KINDS[node.name]]).sort : kinds)
    end
  end

  def encode(nodes, parent)
    nodes.map { |node| encode_node(node, parent) }.join
  end

  def encode_node(node, parent)
    return encode_text(node) if node.text?
    return "\n" if node.name == 'br'
    return encode_emphasis(node, parent) if emphasis?(node)

    encode_marker(node, parent)
  end

  def encode_text(node)
    content = node.content
    @translatable ||= content.match?(%r{[^[:space:]]})

    content = preserved_line_breaks?(node) ? content.gsub(%r{\r\n?}, "\n") : content.gsub(%r{[ \t\r\n\f]+}, ' ')
    content
      .gsub(ESCAPED) { |character| "\\#{character}" }
      .gsub(ContentTranslation::Html::Markdown::UNDERLINE) { |tag| "\\#{tag}" }
  end

  # The line breaks come back as <br>, which displays the same.
  def preserved_line_breaks?(node)
    declared = node.ancestors.lazy.filter_map do |ancestor|
      ancestor['style'].to_s.scan(%r{white-space\s*:\s*([a-z-]+)}i).last&.first if ancestor.element?
    end.first

    PRESERVED_LINE_BREAKS.include?(declared&.downcase)
  end

  def encode_emphasis(node, parent)
    opening, closing = EMPHASIS[node.name]
    closing ||= opening
    leading, content, trailing = encode(node.children, parent).match(%r{\A(\s*)(.*?)(\s*)\z}m).captures

    "#{leading}#{opening}#{content}#{closing}#{trailing}"
  end

  def encode_marker(node, parent)
    # Without attributes a span displays nothing of its own.
    return encode(node.children, parent) if node.name == 'span' && node.attributes.none?

    number = (@markers.size + 1).to_s
    paired = !ContentTranslation::Html.protected?(node) && node.text.match?(%r{[^[:space:]]})

    @markers[number] = { node:, paired:, parent: }

    return "{#{number}/}" if !paired
    return "[#{encode(node.children, number)}][#{number}]" if node.name == 'a'

    "{#{number}}#{encode(node.children, number)}{/#{number}}"
  end

  # Attributes have to be restored, so such an element keeps a marker.
  def emphasis?(node)
    @markdown && EMPHASIS.key?(node.name) && node.attributes.none? && node.text.present?
  end

  def repair(translation)
    translation.gsub(DAMAGED_MARKER) do |token|
      next token if token.start_with?('\\')
      next "{/#{Regexp.last_match(1)}}" if Regexp.last_match(1)

      match = token.gsub(%r{<0x\h\h>}, ' ').match(%r{\A\{[[:space:]]*([/$])?[[:space:]]*([1-9]\d*)[[:space:]]*(/)?[[:space:]]*\}\z})
      next token if !match || (match[1] && match[3])

      match[1] ? "{/#{match[2]}}" : "{#{match[2]}#{match[3]}}"
    end
  end

  # A span closed twice can be dropped when exactly one of the closings leaves a valid translation.
  # Links and emphasis are never guessed.
  def build_without_duplicate_close(translation)
    closings = @markers.filter_map do |number, marker|
      closing = "{/#{number}}"
      closing if marker[:paired] && marker[:node].name == 'span' && translation.scan(closing).size == 2
    end
    return if closings.size != 1

    closing   = closings.first
    positions = [translation.index(closing), translation.rindex(closing)]

    candidates = positions
      .map { |position| translation.dup.tap { |candidate| candidate[position, closing.length] = '' } }
      .uniq
      .filter_map { |candidate| build(candidate) }

    candidates.first if candidates.one?
  end

  def build(translation, emphasis: true)
    root   = document.create_element('div')
    stack  = [Frame.new(root, nil, false)]
    seen   = []
    tokens = ContentTranslation::Html::Markdown.tokens(translation)
    tokens = tokens.reject { |token| %i[open close].include?(token.first) } if !emphasis

    invalid! if tokens.none? { |type, value| type == :text && value.present? }

    tokens.each { |type, value| add_token(type, value, stack, seen) }
    unwrap(stack.pop) while emphasis_frame?(stack.last)

    invalid! if stack.size != 1 || seen.size != @markers.size

    root.children.to_a
  rescue ContentTranslation::Html::InvalidTranslation
    nil
  end

  def add_token(type, value, stack, seen)
    top = stack.last

    case type
    when :text
      top.node.add_child(document.create_text_node(value))
    when :break
      top.node.add_child(document.create_element('br'))
    when :open
      stack << Frame.new(top.node.add_child(document.create_element(value)), top.marker, false)
    when :close
      close_emphasis(value, stack)
    when :marker_close
      stack.pop while emphasis_frame?(stack.last)
      invalid! if !stack.last.own || stack.last.marker != value

      stack.pop
    else
      add_marker(type == :marker_open, value, stack, seen)
    end
  end

  # Models lose the closing of emphasis or write closings in the wrong order, mostly where several
  # meet. Emphasis left open ends with the element around it, and a closing without an opening is
  # left out.
  def close_emphasis(tag, stack)
    return if stack.none? { |frame| emphasis_frame?(frame) && frame.node.name == tag }

    stack.pop while emphasis_frame?(stack.last) && stack.last.node.name != tag
    invalid! if !emphasis_frame?(stack.last)

    stack.pop
  end

  def emphasis_frame?(frame)
    !frame.own && EMPHASIS.key?(frame.node.name)
  end

  # Without an element around it, emphasis left open has no end to guess.
  def unwrap(frame)
    frame.node.replace(frame.node.children)
  end

  # A stray brace leaves the translation unreadable for the scanner.
  def plain_tokens(translation)
    ContentTranslation::Html::Markdown.tokens(repair(translation))
  rescue ContentTranslation::Html::InvalidTranslation
    ContentTranslation::Html::Fallback.text(translation).split(%r{(\n)}).map { |part| part == "\n" ? [:break] : [:text, part] }
  end

  def plain_node(type, value, kept)
    case type
    when :text
      document.create_text_node(value)
    when :break
      document.create_element('br')
    when :placeholder
      marker = @markers[value]
      return if !marker || marker[:paired] || kept.include?(value)

      kept << value
      marker[:node].dup(1)
    end
  end

  def lost_resources(kept)
    elements = @markers.except(*kept).values.flat_map { |marker| marker[:paired] ? [marker[:node]] : [marker[:node], *marker[:node].css('*')] }

    ContentTranslation::Html::Fallback.resources(elements).flat_map do |resource|
      [document.create_text_node(' '), *document.fragment(resource).children]
    end
  end

  def add_marker(paired, number, stack, seen)
    marker = @markers[number]

    invalid! if !marker || seen.include?(number) || marker[:paired] != paired || marker[:parent] != stack.last.marker

    seen << number
    element = stack.last.node.add_child(marker[:node].dup(1))
    return if !paired

    element.children.remove
    stack << Frame.new(element, number, true)
  end

  def invalid!
    raise ContentTranslation::Html::InvalidTranslation
  end

  def document
    @nodes.first.document
  end
end
