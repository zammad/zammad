// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import {
  type Look,
  messageTemplate,
  statusTemplate,
  timestampTemplate,
  typingIndicatorTemplate,
} from './templates.ts'

import type { Message } from './availability.ts'

const TIMESTAMP_EVERY = 2 * 60_000
const TYPING_SHOWN_FOR = 3_000
const SCROLL_SNAP_TOLERANCE = 10

type Said = Pick<Message, 'content' | 'fromAgent'>

// The messages of a chat with what goes between them: times, notices and the sign that the
// agent is typing.
export class Conversation {
  private lastTimestampAt?: number

  private lastAdded?: 'timestamp' | 'other'

  private scrolledToBottom = true

  private typingTimer?: ReturnType<typeof setTimeout>

  private said: Said[] = []

  constructor(
    private readonly body: HTMLElement,
    private readonly scrollHint: HTMLElement,
    private readonly look: Look,
    private readonly today: () => string,
  ) {
    body.addEventListener('scroll', this.detectScrolledToBottom)
    scrollHint.addEventListener('click', () =>
      body.scrollTo({ top: body.scrollHeight, behavior: 'smooth' }),
    )
  }

  clear() {
    clearTimeout(this.typingTimer)

    this.body.innerHTML = ''
    this.said = []
    this.lastTimestampAt = undefined
    this.lastAdded = undefined
    this.scrolledToBottom = true
    this.scrollHint.classList.add('is-hidden')
  }

  // What was said before the page was loaded, or while the connection was lost. Without times:
  // those of the messages are not shown, only when a message arrived.
  showHistory(messages: Message[]) {
    this.clear()

    messages.forEach(({ content, fromAgent }) =>
      this.append(this.message(content, fromAgent ? 'agent' : 'customer', document.hidden)),
    )

    this.scrollToBottom()
  }

  // What the server holds of a conversation that may be shown already, and what the visitor sent
  // that it does not hold yet. Only what is not shown is added, as arrived just now, so times,
  // notices and the sign that the agent is typing stay. Messages have nothing to tell them apart
  // by: a conversation that differs is replaced.
  catchUp(messages: Message[], unanswered: string[] = []) {
    const all: Said[] = [
      ...messages,
      ...unanswered.map((content) => ({ content, fromAgent: false })),
    ]
    const shown =
      this.said.length <= all.length &&
      this.said.every(
        ({ content, fromAgent }, index) =>
          content === all[index].content && fromAgent === all[index].fromAgent,
      )

    if (!shown) this.showHistory(messages)

    all
      .slice(this.said.length)
      .forEach(({ content, fromAgent }) =>
        fromAgent ? this.addAgentMessage(content) : this.addOwnMessage(content),
      )
  }

  addAgentMessage(content: string) {
    this.hideTyping()
    this.addTimestamp()
    this.append(this.message(content, 'agent', document.hidden))
    this.scrollToBottom({ showHint: true })
  }

  addOwnMessage(content: string) {
    this.addTimestamp()

    const typing = this.typingIndicator
    const message = this.message(content, 'customer', false)

    // The sign that the agent is typing stays the last line.
    if (typing) {
      typing.insertAdjacentHTML('beforebegin', message)
      this.lastAdded = 'other'
    } else {
      this.append(message)
    }

    this.scrollToBottom()
  }

  addStatus(status: string) {
    this.addTimestamp()
    this.append(statusTemplate(status))
    this.scrollToBottom()
  }

  showTyping() {
    clearTimeout(this.typingTimer)
    this.typingTimer = setTimeout(() => this.hideTyping(), TYPING_SHOWN_FOR)

    if (this.typingIndicator) return

    this.addTimestamp()
    // Not through append: a time that only the sign followed is still the last thing said.
    this.body.insertAdjacentHTML('beforeend', typingIndicatorTemplate())
    this.scrollToBottom()
  }

  hideTyping() {
    clearTimeout(this.typingTimer)
    this.typingIndicator?.remove()
  }

  markRead() {
    this.body
      .querySelectorAll('.zammad-chat-message--unread')
      .forEach((message) => message.classList.remove('zammad-chat-message--unread'))
  }

  scrollToBottom({ showHint = false } = {}) {
    if (this.scrolledToBottom) {
      this.body.scrollTop = this.body.scrollHeight
    } else if (showHint && this.scrollHint.classList.contains('is-hidden')) {
      this.scrollHint.classList.remove('is-hidden')
      // The hint covers the lower end of the messages.
      this.body.scrollTop += this.scrollHint.offsetHeight
    }
  }

  private get typingIndicator() {
    return this.body.querySelector('.zammad-chat-message--typing')
  }

  private message(content: string, from: 'agent' | 'customer', unread: boolean) {
    this.said.push({ content, fromAgent: from === 'agent' })

    return messageTemplate(this.look, { content, from, unread })
  }

  private append(html: string) {
    this.body.insertAdjacentHTML('beforeend', html)
    this.lastAdded = 'other'

    // An image of the agent comes at its own size, and no stylesheet of the widget fits it.
    this.body
      .querySelectorAll<HTMLImageElement>('.zammad-chat-message--agent img')
      .forEach((image) => {
        image.style.maxWidth ||= '100%'
      })
  }

  // At the start, and when nothing was added for a while.
  private addTimestamp() {
    const now = Date.now()

    if (this.lastTimestampAt && now - this.lastTimestampAt <= TIMESTAMP_EVERY) return

    const timestamp = timestampTemplate(this.today(), new Date(now).toTimeString().slice(0, 5))
    const timestamps = this.body.querySelectorAll('.zammad-chat-timestamp')
    const last = timestamps[timestamps.length - 1]

    this.lastTimestampAt = now

    // A time that nothing followed is replaced by the new one.
    if (this.lastAdded === 'timestamp' && last) {
      last.outerHTML = timestamp
      return
    }

    this.append(timestamp)
    this.lastAdded = 'timestamp'
    this.scrollToBottom()
  }

  private detectScrolledToBottom = () => {
    const { body } = this

    this.scrolledToBottom =
      Math.abs(body.scrollTop + body.offsetHeight - body.scrollHeight) <= SCROLL_SNAP_TOLERANCE

    if (this.scrolledToBottom) this.scrollHint.classList.add('is-hidden')
  }
}
