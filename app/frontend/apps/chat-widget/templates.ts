// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { ZammadChatOptions } from './options.ts'

export const escapeHtml = (text: string) =>
  text.replace(
    /[&<>"']/g,
    (character) =>
      ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[
        character
      ] as string,
  )

export type Look = Pick<ZammadChatOptions, 'flat' | 'fontSize' | 'background'>

const style = (property: string, value: string | undefined) =>
  value ? ` style="${property}: ${escapeHtml(value)}"` : ''

// Markup and class names of the old widget (public/assets/chat/views/*.eco): its stylesheet and the
// stylesheets of websites go by them. Title and scroll hint are HTML, as before.
export const chatTemplate = (
  look: Look,
  texts: { title: string; scrollHint: string; placeholder: string; send: string },
) => `
<div class="zammad-chat${look.flat ? ' zammad-chat--flat' : ''}"${style('font-size', look.fontSize)}>
  <div class="zammad-chat-header js-chat-open"${style('background', look.background)}>
    <div class="zammad-chat-header-controls js-chat-toggle">
      <span class="zammad-chat-agent-status zammad-chat-is-hidden js-chat-status" data-status="online"></span>
      <span class="zammad-chat-header-icon">
        <svg class="zammad-chat-header-icon-open" width="13" height="7" viewBox="0 0 13 7"><path d="M10.807 7l1.4-1.428-5-4.9L6.5-.02l-.7.7-4.9 4.9 1.414 1.413L6.5 2.886 10.807 7z" fill-rule="evenodd"/></svg>
        <svg class="zammad-chat-header-icon-close" width="13" height="13" viewBox="0 0 13 13"><path d="m2.241.12l-2.121 2.121 4.243 4.243-4.243 4.243 2.121 2.121 4.243-4.243 4.243 4.243 2.121-2.121-4.243-4.243 4.243-4.243-2.121-2.121-4.243 4.243-4.243-4.243" fill-rule="evenodd"/></svg>
      </span>
    </div>
    <div class="zammad-chat-agent zammad-chat-is-hidden">
    </div>
    <div class="zammad-chat-welcome">
      <svg class="zammad-chat-icon" viewBox="0 0 24 24" width="24" height="24"><path d="M2 5C2 4 3 3 4 3h16c1 0 2 1 2 2v10C22 16 21 17 20 17H4C3 17 2 16 2 15V5zM12 17l6 4v-4h-6z"/></svg>
      <span class="zammad-chat-welcome-text">${texts.title}</span>
    </div>
  </div>
  <div class="zammad-chat-modal"></div>
  <div class="zammad-scroll-hint is-hidden">
    <svg class="zammad-scroll-hint-icon" width="20" height="18" viewBox="0 0 20 18"><path d="M0,2.00585866 C0,0.898053512 0.898212381,0 1.99079514,0 L18.0092049,0 C19.1086907,0 20,0.897060126 20,2.00585866 L20,11.9941413 C20,13.1019465 19.1017876,14 18.0092049,14 L1.99079514,14 C0.891309342,14 0,13.1029399 0,11.9941413 L0,2.00585866 Z M10,14 L16,18 L16,14 L10,14 Z" fill-rule="evenodd"/></svg>
    ${texts.scrollHint}
  </div>
  <div class="zammad-chat-body"></div>
  <form class="zammad-chat-controls">
    <div class="zammad-chat-input" rows="1" placeholder="${escapeHtml(texts.placeholder)}" contenteditable="true"></div>
    <button type="submit" class="zammad-chat-button zammad-chat-send"${style('background', look.background)}>${escapeHtml(texts.send)}</button>
  </form>
</div>`

const loadingAnimation = `
<span class="zammad-chat-loading-animation">
  <span class="zammad-chat-loading-circle"></span>
  <span class="zammad-chat-loading-circle"></span>
  <span class="zammad-chat-loading-circle"></span>
</span>`

export const loaderTemplate = (texts: { connecting: string }) => `${loadingAnimation}
<span class="zammad-chat-modal-text">${escapeHtml(texts.connecting)}</span>`

// The texts are translations with markup of their own.
export const waitingTemplate = (texts: { busy: string; position: string }) => `
<div class="zammad-chat-modal-text">${loadingAnimation}
  ${texts.busy}<br>
  ${texts.position}
</div>`

export const timeoutTemplate = (look: Look, texts: { reason: string; restart: string }) => `
<div class="zammad-chat-modal-text">
  ${texts.reason}
  <br>
  <div class="zammad-chat-button js-restart"${style('background', look.background)}>${texts.restart}</div>
</div>`

export const agentTemplate = (agent: { name: string; avatar?: string | null }) => `
${agent.avatar ? `<img class="zammad-chat-agent-avatar" src="${escapeHtml(agent.avatar)}">` : ''}
<span class="zammad-chat-agent-sentence">
  <span class="zammad-chat-agent-name">${escapeHtml(agent.name)}</span>
</span>`

// The content is HTML: of the agent as the server sanitized it, of the visitor as they typed it.
export const messageTemplate = (
  look: Look,
  message: { content: string; from: 'agent' | 'customer'; unread: boolean },
) => `
<div class="zammad-chat-message zammad-chat-message--${message.from}${message.unread ? ' zammad-chat-message--unread' : ''}">
  <span class="zammad-chat-message-body"${message.from === 'customer' ? style('background', look.background) : ''}>${message.content}</span>
</div>`

export const typingIndicatorTemplate = () => `
<div class="zammad-chat-message zammad-chat-message--typing zammad-chat-message--agent">
  <span class="zammad-chat-message-body">${loadingAnimation}
  </span>
</div>`

export const statusTemplate = (status: string) => `
<div class="zammad-chat-status">
  <div class="zammad-chat-status-inner">
    ${status}
  </div>
</div>`

export const timestampTemplate = (label: string, time: string) =>
  `<div class="zammad-chat-timestamp"><strong>${escapeHtml(label)}</strong> ${escapeHtml(time)}</div>`
