// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { cleanPastedHtml, plainTextToHtml } from '../paste.ts'

describe('cleanPastedHtml', () => {
  it.each([
    ['<b>bold</b> <strong>strong</strong>', '<b>bold</b> <strong>strong</strong>'],
    ['<i>italic</i> <em>em</em> <u>u</u> <s>s</s>', '<i>italic</i> <em>em</em> <u>u</u> <s>s</s>'],
    ['<ul><li>one</li></ul><ol><li>two</li></ol>', '<ul><li>one</li></ul><ol><li>two</li></ol>'],
    [
      '<table><tbody><tr><th>a</th><td>b</td></tr></tbody></table>',
      '<table><tbody><tr><th>a</th><td>b</td></tr></tbody></table>',
    ],
    [
      '<h1>Title</h1><h3>Sub</h3><p>Text<br>more</p>',
      '<h1>Title</h1><h3>Sub</h3><p>Text<br>more</p>',
    ],
    [
      '<blockquote>quote</blockquote><pre><code>x</code></pre>',
      '<blockquote>quote</blockquote><pre><code>x</code></pre>',
    ],
  ])('keeps the formatting of %s', (html, expected) => {
    expect(cleanPastedHtml(html)).toBe(expected)
  })

  it('removes every attribute', () => {
    expect(
      cleanPastedHtml(
        '<p class="MsoNormal" style="color: red" onclick="alert(1)" data-x="1"><b id="b">x</b></p>',
      ),
    ).toBe('<p><b>x</b></p>')
  })

  it('keeps the text of links, fonts, spans and unknown tags without them', () => {
    expect(
      cleanPastedHtml(
        '<a href="https://example.com">link</a> <font color="red">font</font> <span>span</span> <small>s</small> <custom-tag>c</custom-tag>',
      ),
    ).toBe('link font span s c')
  })

  it.each([
    '<img src="x" onerror="alert(1)">',
    '<script>alert(1)</script>',
    '<style>body { display: none }</style>',
    '<iframe src="https://example.com"></iframe>',
    '<svg><circle onload="alert(1)"></circle></svg>',
    '<input value="x"><select><option>o</option></select><button>b</button>',
    '<object data="x"></object><embed src="x">',
    '<video src="x"></video><audio src="x"></audio>',
    '<noscript>n</noscript><template>t</template>',
  ])('removes %s with its content', (html) => {
    expect(cleanPastedHtml(`a${html}b`)).toBe('ab')
  })

  it('keeps the text of a text area', () => {
    expect(cleanPastedHtml('<textarea>typed</textarea>')).toBe('<div>typed</div>')
  })

  it('removes comments, among them the conditional comments of Word', () => {
    expect(cleanPastedHtml('a<!--[if gte mso 9]><xml>x</xml><![endif]-->b<!-- note -->c')).toBe(
      'abc',
    )
  })

  it('takes what Word puts on the clipboard apart', () => {
    const word = `
      <html xmlns:o="urn:schemas-microsoft-com:office:office">
      <head><meta name="Generator" content="Microsoft Word 15"><style>p.MsoNormal { margin: 0 }</style></head>
      <body lang="DE"><!--StartFragment-->
      <p class="MsoNormal"><b><span style="font-family:Calibri">Hello</span></b><o:p></o:p></p>
      <!--EndFragment--></body></html>`

    expect(cleanPastedHtml(word).trim()).toBe('<p><b>Hello</b></p>')
  })

  it('escapes the text it keeps', () => {
    expect(cleanPastedHtml('<p>&lt;img src=x onerror=alert(1)&gt;</p>')).toBe(
      '<p>&lt;img src=x onerror=alert(1)&gt;</p>',
    )
  })

  it('gives nothing for a clipboard without markup', () => {
    expect(cleanPastedHtml('')).toBe('')
  })
})

describe('plainTextToHtml', () => {
  it('gives every line a block of its own, and an empty one a line break', () => {
    expect(plainTextToHtml('one\n\ntwo\r\nthree')).toBe(
      '<div>one</div><div><br></div><div>two</div><div>three</div>',
    )
  })

  it('escapes what looks like markup', () => {
    expect(plainTextToHtml('<img src=x onerror=alert(1)> & co')).toBe(
      '<div>&lt;img src=x onerror=alert(1)&gt; &amp; co</div>',
    )
  })
})
