# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe ContentTranslation::Html::Fallback do
  subject(:rendered) { described_class.new(response, Loofah.html5_fragment(html)).render }

  let(:html)     { '<p>Hello</p>' }
  let(:response) { "{s1}\nHallo **John**,\nwie {1}geht's{/1}? {2/}\n{s2}\n\\*Nicht\\* fett \\{1\\}." }

  it 'renders the text as prose, a paragraph per section' do
    expect(rendered).to eq('<div>Hallo John,<br>wie geht&#39;s?</div><div>*Nicht* fett {1}.</div>')
  end

  context 'with asterisks that are not formatting' do
    let(:response) { "{s1}\n2 * 3 = 6, Karte ****1234, **fett**" }

    it 'keeps them' do
      expect(rendered).to eq('<div>2 * 3 = 6, Karte ****1234, fett</div>')
    end
  end

  context 'with links, strikethrough and underline' do
    let(:response) { "{s1}\nLies [die **Anleitung**][1], ~~nicht~~ <u>heute</u> \\[x\\]" }

    it 'renders the text without the formatting' do
      expect(rendered).to eq('<div>Lies die Anleitung, nicht heute [x]</div>')
    end
  end

  context 'with links, strikethrough and underline next to a stray brace' do
    let(:response) { "{s1}\nLies { [die Anleitung][1], ~~nicht~~ <u>heute</u>" }

    it 'renders the text without the formatting' do
      expect(rendered).to eq('<div>Lies { die Anleitung, nicht heute</div>')
    end
  end

  context 'with a link with a space before its number next to a stray brace' do
    let(:response) { "{s1}\nLies { [die Anleitung] [1], ~~nicht~~ <u>heute</u>" }

    it 'renders the text without the formatting' do
      expect(rendered).to eq('<div>Lies { die Anleitung, nicht heute</div>')
    end
  end

  context 'with a link over two lines next to a stray brace' do
    let(:response) { "{s1}\nLies { [die\nAnleitung][1]" }

    it 'renders the text without the formatting' do
      expect(rendered).to eq('<div>Lies { die<br>Anleitung</div>')
    end
  end

  context 'with literal brackets inside a link next to a stray brace' do
    let(:response) { "{s1}\nLies { [die \\[Anleitung\\] jetzt][1]" }

    it 'keeps them and drops only the link formatting' do
      expect(rendered).to eq('<div>Lies { die [Anleitung] jetzt</div>')
    end
  end

  context 'with brackets that are not a link next to a stray brace' do
    let(:response) { "{s1}\nRetry { after [HTTP 500], see [the guide] [1] and \\[x\\]" }

    it 'keeps them and drops only the link formatting' do
      expect(rendered).to eq('<div>Retry { after [HTTP 500], see the guide and [x]</div>')
    end
  end

  context 'with a stray brace in the answer' do
    let(:response) { "{s1}\nHallo { **Welt** 2 * 3" }

    it 'renders the text without the formatting' do
      expect(rendered).to eq('<div>Hallo { Welt 2  3</div>')
    end
  end

  context 'with HTML in the answer' do
    let(:response) { "{s1}\n<script>alert(1)</script><b>Hallo</b>" }

    it 'renders it as text' do
      expect(rendered).to eq('<div>&lt;script&gt;alert(1)&lt;/script&gt;&lt;b&gt;Hallo&lt;/b&gt;</div>')
    end
  end

  context 'with section markers on the line of their text' do
    let(:response) { "{s1} Hallo\n{s2} Welt **x**" }

    it 'drops them like the ones on their own line' do
      expect(rendered).to eq('<div>Hallo</div><div>Welt x</div>')
    end
  end

  context 'with escaped markers in the text' do
    let(:response) { "{s1}\nSiehe \\{s1} und \\{s2\\}, \\{1} und \\{/2}" }

    it 'keeps them as text' do
      expect(rendered).to eq('<div>Siehe {s1} und {s2}, {1} und {/2}</div>')
    end
  end

  context 'with an answer without section markers' do
    let(:response) { "Hallo\n\nWelt" }

    it 'renders all of it' do
      expect(rendered).to eq('<div>Hallo<br><br>Welt</div>')
    end
  end

  context 'with resources in the original' do
    let(:html) do
      <<~HTML
        <p>See <a href="https://example.com/a">A</a>, <a href="https://example.com/a">A again</a> and <a name="anchor">no link</a>.</p>
        <p><a href="https://example.com/b"><img src="cid:logo" alt="Logo"></a></p>
        <pre><code>ls -la</code></pre>
        <p>Run <code>make</code> in <span translate="no">Zammad</span> <span translate="yes">translated</span>.</p>
      HTML
    end

    it 'lists the links, images and protected content of the original after the text' do
      expect(rendered).to end_with(
        '<div><a href="https://example.com/a">https://example.com/a</a></div>' \
        '<div><a href="https://example.com/b">https://example.com/b</a></div>' \
        '<div><img src="cid:logo" alt="Logo"></div>' \
        '<div><pre><code>ls -la</code></pre></div>' \
        '<div><code>make</code></div>' \
        '<div><span translate="no">Zammad</span></div>'
      )
    end
  end

  context 'with an answer without text' do
    let(:response) { "{s1}\n{1/} **\n{s2}\n" }

    it 'renders nothing' do
      expect(rendered).to be_nil
    end
  end

  context 'with an answer that is not text' do
    let(:response) { { 'translation' => 'Hallo' } }

    it 'renders nothing' do
      expect(rendered).to be_nil
    end
  end

  describe '.texts' do
    it 'answers with the text of every section, without markers and formatting' do
      expect(described_class.texts(response)).to eq(["Hallo John,\nwie geht's?", '*Nicht* fett {1}.'])
    end

    it 'leaves out a section without text' do
      expect(described_class.texts("{s1}\n{1/} **\n{s2}\nHallo")).to eq(['Hallo'])
    end

    it 'takes a damaged section marker on its own line for a marker' do
      expect(described_class.texts("{salli}\nHallo\n{s 대해서 2}\nWelt")).to eq(%w[Hallo Welt])
    end

    it 'takes such a line for text when the answer has all of its markers without it' do
      expect(described_class.texts("{s1}\nHallo\n{s2}\n{status}", sections: 2)).to eq(%w[Hallo {status}])
    end
  end
end
