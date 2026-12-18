// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { escapeHtml } from './templates.ts'

// Formatting a message keeps. Its attributes never: styles, classes and links stay out.
const KEPT = new Set([
  'B',
  'STRONG',
  'I',
  'EM',
  'U',
  'S',
  'STRIKE',
  'DEL',
  'INS',
  'SUB',
  'SUP',
  'BR',
  'P',
  'DIV',
  'UL',
  'OL',
  'LI',
  'DL',
  'DT',
  'DD',
  'TABLE',
  'CAPTION',
  'THEAD',
  'TBODY',
  'TFOOT',
  'TR',
  'TH',
  'TD',
  'H1',
  'H2',
  'H3',
  'H4',
  'H5',
  'H6',
  'BLOCKQUOTE',
  'PRE',
  'CODE',
  'HR',
])

const REMOVED = new Set([
  'IMG',
  'PICTURE',
  'SVG',
  'MATH',
  'INPUT',
  'SELECT',
  'BUTTON',
  'STYLE',
  'SCRIPT',
  'NOSCRIPT',
  'TEMPLATE',
  'APPLET',
  'EMBED',
  'OBJECT',
  'NOFRAMES',
  'CANVAS',
  'VIDEO',
  'AUDIO',
  'FRAME',
  'FRAMESET',
  'IFRAME',
  'META',
  'LINK',
  'TITLE',
  'HEAD',
  'FIELDSET',
])

const rebuild = (source: Node, target: Node) => {
  source.childNodes.forEach((node) => {
    if (node.nodeType === Node.TEXT_NODE) {
      target.appendChild(document.createTextNode(node.textContent ?? ''))
      return
    }

    if (node.nodeType !== Node.ELEMENT_NODE) return

    const name = (node as Element).tagName.toUpperCase()

    if (REMOVED.has(name)) return

    // A text area keeps its text, like the old widget.
    if (KEPT.has(name) || name === 'TEXTAREA') {
      const element = document.createElement(name === 'TEXTAREA' ? 'div' : name)

      target.appendChild(element)
      rebuild(node, element)
      return
    }

    // Links, fonts, spans and what is unknown, such as the namespaced tags of Word, give their
    // content only.
    rebuild(node, target)
  })
}

// What the clipboard brings is copied into new elements: nothing of it but the names of the kept
// tags and the text gets into the page of the website. The server cleans the message anyway.
export const cleanPastedHtml = (html: string) => {
  // Nothing in a document of the parser runs or loads.
  const source = new DOMParser().parseFromString(html, 'text/html').body
  const target = document.createElement('div')

  rebuild(source, target)

  return target.innerHTML
}

export const plainTextToHtml = (text: string) =>
  text
    .replace(/\r\n?/g, '\n')
    .split('\n')
    .map((line) => (line ? `<div>${escapeHtml(line)}</div>` : '<div><br></div>'))
    .join('')
