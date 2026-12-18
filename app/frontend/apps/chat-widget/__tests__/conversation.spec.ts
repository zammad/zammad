// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/* eslint-disable no-restricted-syntax -- the stylesheet of the widget goes by the class names, and jsdom loads no stylesheet */

import { Conversation } from '../conversation.ts'

describe('Conversation', () => {
  let body: HTMLElement
  let scrollHint: HTMLElement
  let conversation: Conversation

  const lines = () => [...body.children].map((line) => line.className)

  const layout = ({ scrollTop = 0, offsetHeight = 100, scrollHeight = 100 }) => {
    Object.defineProperty(body, 'offsetHeight', { configurable: true, value: offsetHeight })
    Object.defineProperty(body, 'scrollHeight', { configurable: true, value: scrollHeight })

    body.scrollTop = scrollTop
    body.dispatchEvent(new Event('scroll'))
  }

  beforeEach(() => {
    vi.useFakeTimers()
    vi.setSystemTime(new Date(2026, 0, 5, 9, 30))

    body = document.createElement('div')
    scrollHint = document.createElement('div')
    scrollHint.className = 'zammad-scroll-hint is-hidden'
    document.body.append(scrollHint, body)

    conversation = new Conversation(
      body,
      scrollHint,
      { flat: false, background: '#494d52' },
      () => 'Heute',
    )
  })

  afterEach(() => {
    document.body.innerHTML = ''
    vi.useRealTimers()
  })

  describe('messages', () => {
    it('shows a message of the agent as the HTML the server sent', () => {
      conversation.addAgentMessage('Hello <b>there</b>')

      const message = body.querySelector('.zammad-chat-message--agent .zammad-chat-message-body')

      expect(message?.innerHTML).toBe('Hello <b>there</b>')
      expect(message).not.toHaveAttribute('style')
    })

    it('fits an image of the agent into the bubble, unless it has a width of its own', () => {
      conversation.addAgentMessage('<img src="a.png"><img src="b.png" style="max-width: 200px">')

      const [first, second] = body.querySelectorAll('img')

      expect(first.style.maxWidth).toBe('100%')
      expect(second.style.maxWidth).toBe('200px')
    })

    it('leaves an image of the visitor as it was inserted', () => {
      conversation.addOwnMessage('<img src="a.png" style="width: 100%; max-width: 460px">')

      expect(body.querySelector('img')?.style.maxWidth).toBe('460px')
    })

    it('shows a message of the visitor in the colour of the widget', () => {
      conversation.addOwnMessage('Hi')

      const message = body.querySelector('.zammad-chat-message--customer .zammad-chat-message-body')

      expect(message).toHaveTextContent('Hi')
      expect(message).toHaveStyle({ background: '#494d52' })
    })

    it('marks what arrives while the page is hidden as unread, until the visitor reacts', () => {
      const hidden = vi.spyOn(document, 'hidden', 'get').mockReturnValue(true)

      conversation.addAgentMessage('Hello')

      hidden.mockRestore()

      expect(body.querySelector('.zammad-chat-message')).toHaveClass('zammad-chat-message--unread')

      conversation.markRead()

      expect(body.querySelector('.zammad-chat-message')).not.toHaveClass(
        'zammad-chat-message--unread',
      )
    })

    it('shows a notice', () => {
      conversation.addStatus('Chat closed by <strong>Anna</strong>')

      expect(body.querySelector('.zammad-chat-status-inner')?.innerHTML.trim()).toBe(
        'Chat closed by <strong>Anna</strong>',
      )
    })

    it('replaces what is shown by what was said before, without times', () => {
      conversation.addAgentMessage('Shown')

      conversation.showHistory([
        { content: 'Hello', createdAt: '2026-01-05T09:00:00Z', fromAgent: true },
        { content: 'Hi', createdAt: '2026-01-05T09:01:00Z', fromAgent: false },
      ])

      expect(lines()).toEqual([
        'zammad-chat-message zammad-chat-message--agent',
        'zammad-chat-message zammad-chat-message--customer',
      ])
      expect(body).not.toHaveTextContent('Shown')
    })
  })

  describe('catching up with what the server holds', () => {
    const said = (content: string, fromAgent: boolean) => ({
      content,
      createdAt: '2026-01-05T09:00:00Z',
      fromAgent,
    })

    const hello = said('Hello', true)
    const hi = said('Hi', false)

    it('leaves a conversation alone that shows it all, with its time and the sign that the agent types', () => {
      conversation.addAgentMessage('Hello')
      conversation.addOwnMessage('Hi')
      conversation.addOwnMessage('Not answered yet')
      conversation.showTyping()

      const shown = body.innerHTML

      conversation.catchUp([hello, hi], ['Not answered yet'])

      expect(body.innerHTML).toBe(shown)
      expect(lines()).toEqual([
        'zammad-chat-timestamp',
        'zammad-chat-message zammad-chat-message--agent',
        'zammad-chat-message zammad-chat-message--customer',
        'zammad-chat-message zammad-chat-message--customer',
        'zammad-chat-message zammad-chat-message--typing zammad-chat-message--agent',
      ])
    })

    it('adds what is not shown yet as arrived just now, below what is', () => {
      conversation.showHistory([hello])
      conversation.addStatus('Connection lost')

      conversation.catchUp([hello, hi, said('Still there?', true)], ['Yes'])

      expect(lines()).toEqual([
        'zammad-chat-message zammad-chat-message--agent',
        'zammad-chat-timestamp',
        'zammad-chat-status',
        'zammad-chat-message zammad-chat-message--customer',
        'zammad-chat-message zammad-chat-message--agent',
        'zammad-chat-message zammad-chat-message--customer',
      ])
      expect(body.lastElementChild).toHaveTextContent('Yes')
    })

    it('shows it with a time in a conversation that showed nothing yet', () => {
      conversation.catchUp([hello])

      expect(lines()).toEqual([
        'zammad-chat-timestamp',
        'zammad-chat-message zammad-chat-message--agent',
      ])
    })

    it('adds a message that was shown before only once more, when the server holds it twice', () => {
      conversation.addAgentMessage('Hello')

      conversation.catchUp([hello, hello])

      expect(body.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(2)
    })

    it.each([
      { differs: 'in a message', held: [said('Hello!', true), hi] },
      { differs: 'in who said it', held: [hello, said('Hi', true)] },
      { differs: 'in the order', held: [hi, hello] },
      { differs: 'by a message the server does not hold', held: [hello] },
    ])(
      'replaces a conversation that differs $differs, and keeps what the visitor sent meanwhile',
      ({ held }) => {
        conversation.addAgentMessage('Hello')
        conversation.addOwnMessage('Hi')
        conversation.showTyping()

        conversation.catchUp(held, ['Not answered yet'])

        expect(
          [...body.querySelectorAll('.zammad-chat-message')].map((message) =>
            message.textContent?.trim(),
          ),
        ).toEqual([...held.map(({ content }) => content), 'Not answered yet'])
        expect(body.querySelector('.zammad-chat-message--typing')).toBeNull()
        // The time of the message that is added, none of those that were said before.
        expect(lines().indexOf('zammad-chat-timestamp')).toBe(held.length)
      },
    )
  })

  describe('times', () => {
    it('shows the time at the start, and again once nothing was added for over two minutes', async () => {
      conversation.addAgentMessage('Hello')

      expect(lines()).toEqual([
        'zammad-chat-timestamp',
        'zammad-chat-message zammad-chat-message--agent',
      ])
      expect(body.querySelector('.zammad-chat-timestamp')).toHaveTextContent('Heute 09:30')

      await vi.advanceTimersByTimeAsync(120_000)

      conversation.addOwnMessage('Hi')

      expect(body.querySelectorAll('.zammad-chat-timestamp')).toHaveLength(1)

      await vi.advanceTimersByTimeAsync(121_000)

      conversation.addAgentMessage('Still there?')

      const timestamps = body.querySelectorAll('.zammad-chat-timestamp')

      expect(timestamps).toHaveLength(2)
      expect(timestamps[1]).toHaveTextContent('Heute 09:34')
      expect(body.lastElementChild).toHaveTextContent('Still there?')
    })

    it('moves on a time that nothing was said after', async () => {
      conversation.showTyping()

      await vi.advanceTimersByTimeAsync(180_000)

      conversation.addAgentMessage('Hello')

      expect(lines()).toEqual([
        'zammad-chat-timestamp',
        'zammad-chat-message zammad-chat-message--agent',
      ])
      expect(body.querySelector('.zammad-chat-timestamp')).toHaveTextContent('Heute 09:33')
    })

    it('starts over with the times once it was cleared', () => {
      conversation.addAgentMessage('Hello')
      conversation.clear()

      expect(body).toBeEmptyDOMElement()

      conversation.addAgentMessage('Hello again')

      expect(body.querySelectorAll('.zammad-chat-timestamp')).toHaveLength(1)
    })
  })

  describe('typing of the agent', () => {
    it('shows one sign for three seconds after the last time the agent typed', async () => {
      conversation.showTyping()

      await vi.advanceTimersByTimeAsync(2_000)

      conversation.showTyping()

      expect(body.querySelectorAll('.zammad-chat-message--typing')).toHaveLength(1)

      await vi.advanceTimersByTimeAsync(2_900)

      expect(body.querySelector('.zammad-chat-message--typing')).not.toBeNull()

      await vi.advanceTimersByTimeAsync(100)

      expect(body.querySelector('.zammad-chat-message--typing')).toBeNull()
    })

    it('removes the sign when the message arrives', () => {
      conversation.showTyping()
      conversation.addAgentMessage('Hello')

      expect(body.querySelector('.zammad-chat-message--typing')).toBeNull()
      expect(body.lastElementChild).toHaveTextContent('Hello')
    })

    it('keeps the sign below a message the visitor sends meanwhile', () => {
      conversation.showTyping()
      conversation.addOwnMessage('Hi')

      expect(lines()).toEqual([
        'zammad-chat-timestamp',
        'zammad-chat-message zammad-chat-message--customer',
        'zammad-chat-message zammad-chat-message--typing zammad-chat-message--agent',
      ])
    })
  })

  describe('scrolling', () => {
    it('follows the messages while the visitor reads the newest', () => {
      layout({ scrollTop: 395, offsetHeight: 100, scrollHeight: 500 })

      conversation.addAgentMessage('Hello')

      expect(body.scrollTop).toBe(500)
      expect(scrollHint).toHaveClass('is-hidden')
    })

    it('stays where the visitor reads older messages, and hints at a new one of the agent', () => {
      Object.defineProperty(scrollHint, 'offsetHeight', { configurable: true, value: 30 })
      layout({ scrollTop: 200, offsetHeight: 100, scrollHeight: 500 })

      conversation.addOwnMessage('Hi')

      expect(scrollHint).toHaveClass('is-hidden')

      conversation.addAgentMessage('Hello')

      expect(scrollHint).not.toHaveClass('is-hidden')
      expect(body.scrollTop).toBe(230)
    })

    it('stays where the visitor reads when further messages of the agent follow the hint', () => {
      Object.defineProperty(scrollHint, 'offsetHeight', { configurable: true, value: 30 })
      layout({ scrollTop: 200, offsetHeight: 100, scrollHeight: 500 })

      conversation.addAgentMessage('Hello')
      conversation.addAgentMessage('Are you still there?')

      expect(scrollHint).not.toHaveClass('is-hidden')
      expect(body.scrollTop).toBe(230)
    })

    it('makes room for the hint again once the visitor has read the newest in between', () => {
      Object.defineProperty(scrollHint, 'offsetHeight', { configurable: true, value: 30 })
      layout({ scrollTop: 200, offsetHeight: 100, scrollHeight: 500 })

      conversation.addAgentMessage('Hello')

      layout({ scrollTop: 400, offsetHeight: 100, scrollHeight: 500 })
      layout({ scrollTop: 200, offsetHeight: 100, scrollHeight: 500 })

      conversation.addAgentMessage('Are you still there?')

      expect(scrollHint).not.toHaveClass('is-hidden')
      expect(body.scrollTop).toBe(230)
    })

    it('scrolls to the newest on a click on the hint, which then goes away', () => {
      Object.defineProperty(body, 'scrollTo', { value: vi.fn() })

      layout({ scrollTop: 200, offsetHeight: 100, scrollHeight: 500 })
      conversation.addAgentMessage('Hello')

      scrollHint.click()

      expect(body.scrollTo).toHaveBeenCalledWith({ top: 500, behavior: 'smooth' })

      layout({ scrollTop: 400, offsetHeight: 100, scrollHeight: 500 })

      expect(scrollHint).toHaveClass('is-hidden')
    })
  })
})
