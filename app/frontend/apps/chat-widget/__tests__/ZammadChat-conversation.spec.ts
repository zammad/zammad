// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/* eslint-disable no-restricted-syntax -- the widget tells its stylesheet and the website what it shows by class names, and jsdom loads no stylesheet */

import { GraphqlCable, GraphqlError } from '../cable.ts'
import { convertImage } from '../image.ts'
import { ZammadChat } from '../ZammadChat.ts'

import { fakeServer } from './support/server.ts'

import type { Mock } from 'vitest'

vi.mock('../cable.ts')

vi.mock('../image.ts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../image.ts')>()),
  // jsdom has no canvas, the conversion is covered by the browser spec.
  convertImage: vi.fn(async () => ({ dataUrl: 'data:image/jpeg;base64,AAAA', width: 920 })),
}))

const TOKEN_NAME = 'zammadChatSessionToken'
const UNSENT_NAME = 'zammadChatUnsentMessage'

const anna = { name: 'Anna Agent', avatar: 'https://zammad.example.com/api/v1/users/image/abc' }
const bert = { name: 'Bert Agent', avatar: null }

const agentMessage = (content: string, createdAt = '2026-01-05T09:00:00Z') => ({
  content,
  createdAt,
  fromAgent: true,
})

describe('ZammadChat, with a chat', () => {
  let server: ReturnType<typeof fakeServer>
  let reload: Mock<() => void>
  let chat: ZammadChat

  const settle = () => vi.advanceTimersByTimeAsync(0)

  const find = (selector: string) => chat.el?.querySelector<HTMLElement>(selector) as HTMLElement
  const modal = () => find('.zammad-chat-modal')
  const input = () => find('.zammad-chat-input')
  const badge = () => find('.zammad-chat-agent-status')

  const load = async (options: Record<string, unknown> = {}) => {
    chat = new ZammadChat(
      { chatId: 7, cssAutoload: false, ...options },
      {
        scriptAddress: 'https://zammad.example.com/chat/widget.js',
        locales: [],
        digest: '',
        reload,
      },
    )

    await settle()
  }

  // Including the state it then asks for.
  const subscribe = async (reconnected = false) => {
    server.confirmSubscription(reconnected)

    await vi.advanceTimersByTimeAsync(1_000)
  }

  // The visitor opens the widget, and Zammad puts them on the waiting list.
  const open = async () => {
    find('.js-chat-open').click()
    chat.el?.dispatchEvent(new Event('transitionend'))

    await settle()

    server.confirmSubscription()

    await settle()
  }

  const closeWidget = async () => {
    find('.js-chat-toggle').click()
    chat.el?.dispatchEvent(new Event('transitionend'))

    await settle()
  }

  const accept = () => server.update({ agent: anna })

  // A heartbeat, for example, finds the session closed. The cable is mocked, and its error class with it.
  const sessionNotFound = () =>
    server.handlers?.error?.(
      Object.defineProperty(Object.create(GraphqlError.prototype), 'type', {
        value: 'ActiveRecord::RecordNotFound',
      }),
    )

  const write = (html: string) => {
    input().innerHTML = html
    input().dispatchEvent(new Event('input'))
  }

  const pressEnter = (init: KeyboardEventInit = {}) => {
    const event = new KeyboardEvent('keydown', { key: 'Enter', cancelable: true, ...init })

    input().dispatchEvent(event)

    return event
  }

  const send = (html: string) => {
    write(html)
    pressEnter()
  }

  beforeEach(() => {
    vi.useFakeTimers()

    server = fakeServer()
    reload = vi.fn()
  })

  afterEach(() => {
    chat.destroy({ remove: true })

    document.body.innerHTML = ''
    window.sessionStorage.clear()
    window.location.hash = ''

    vi.clearAllMocks()
    vi.useRealTimers()
  })

  describe('waiting for an agent', () => {
    it('starts a session for the topic on the page the visitor is on, and keeps its token', async () => {
      await load()
      await open()

      expect(server.runs('chatVisitorStart')).toEqual([{ topicId: 7, url: window.location.href }])
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('visitor-token')
      expect(server.runs('chatVisitorSessionUpdates')).toEqual([{ sessionToken: 'visitor-token' }])
    })

    it('shows that it connects for ten seconds, then the place on the waiting list', async () => {
      await load()
      await open()

      await vi.advanceTimersByTimeAsync(9_900)

      expect(modal()).toHaveTextContent('Connecting')

      await vi.advanceTimersByTimeAsync(100)

      expect(modal()).toHaveTextContent('All colleagues are busy.')
      expect(modal()).toHaveTextContent('You are on waiting list position 2.')
      expect(modal().querySelector('strong')).toHaveTextContent('2')
    })

    it('tells why when Zammad no longer offers a chat, as on a load', async () => {
      const onError = vi.fn()

      await load({ onError })

      server.state = { state: 'offline' }
      // The cable is mocked, and its error class with it.
      server.startError = Object.defineProperty(Object.create(GraphqlError.prototype), 'type', {
        value: 'Exceptions::Forbidden',
      })

      await open()

      expect(onError).toHaveBeenCalledExactlyOnceWith('Zammad Chat: No agent online')
      expect(find('.zammad-chat-status')).toHaveTextContent('Zammad Chat: No agent online')
      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(chat.state).toBe('offline')
      expect(server.runs('chatVisitorSessionUpdates')).toEqual([])
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
    })

    it('shows the place it has by then, and follows it from there on', async () => {
      await load()
      await open()

      server.sessionState = { state: 'waiting', position: 1 }
      server.update({ position: 1 })

      expect(modal()).toHaveTextContent('Connecting')

      await vi.advanceTimersByTimeAsync(10_000)

      expect(modal()).toHaveTextContent('You are on waiting list position 1.')

      server.update({ position: 3 })

      expect(modal()).toHaveTextContent('You are on waiting list position 3.')
    })

    it('shows nothing of an agent who is not there yet', async () => {
      await load()
      await open()

      server.update({ message: agentMessage('Hello') })
      server.update({ typing: true })

      expect(find('.zammad-chat-body')).toBeEmptyDOMElement()
      expect(find('.zammad-chat-agent')).toHaveClass('zammad-chat-is-hidden')
    })

    it('apologizes and ends the session when no agent accepts for the waiting list time', async () => {
      await load({ waitingListTimeout: 2 })
      await open()

      await vi.advanceTimersByTimeAsync(10_000 + 119_000)

      expect(modal()).toHaveTextContent('You are on waiting list position')

      await vi.advanceTimersByTimeAsync(1_000)

      expect(modal()).toHaveTextContent('We are sorry, it is taking longer than expected')
      expect(server.runs('chatVisitorEnd')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(chat.state).toBe('offline')
    })

    it('waits the whole waiting list time again whenever the visitor moves up', async () => {
      await load({ waitingListTimeout: 2 })
      await open()

      await vi.advanceTimersByTimeAsync(10_000 + 100_000)

      server.sessionState = { state: 'waiting', position: 1 }
      server.update({ position: 1 })

      await vi.advanceTimersByTimeAsync(110_000)

      expect(modal()).toHaveTextContent('You are on waiting list position 1.')

      await vi.advanceTimersByTimeAsync(10_000)

      expect(modal()).toHaveTextContent('We are sorry')
    })

    it('offers a new conversation there, which loads the page anew', async () => {
      await load({ waitingListTimeout: 2 })
      await open()

      await vi.advanceTimersByTimeAsync(10_000 + 120_000)

      const restart = modal().querySelector<HTMLElement>('.js-restart')

      expect(restart).toHaveTextContent('Start new conversation')

      restart?.click()

      expect(reload).toHaveBeenCalledOnce()
    })

    it('no longer waits once an agent accepted', async () => {
      await load({ waitingListTimeout: 2, inactiveTimeout: 60 })
      await open()

      await vi.advanceTimersByTimeAsync(10_000)

      accept()

      await vi.advanceTimersByTimeAsync(300_000)

      expect(modal()).toBeEmptyDOMElement()
      expect(server.runs('chatVisitorEnd')).toEqual([])
    })

    it('never shows the waiting list to a visitor who is accepted within the ten seconds', async () => {
      await load()
      await open()

      accept()

      await vi.advanceTimersByTimeAsync(20_000)

      expect(modal()).toBeEmptyDOMElement()
    })

    it('takes it from the state when the agent accepted before it was subscribed', async () => {
      await load()

      find('.js-chat-open').click()

      await settle()

      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Welcome!')] }

      await subscribe()

      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(find('.zammad-chat-message--agent')).toHaveTextContent('Welcome!')
    })

    it('catches up on an accept it missed, once the agent writes', async () => {
      await load()
      await open()

      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }
      server.update({ message: agentMessage('Hello') })

      await settle()

      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(chat.el?.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(1)
      expect(chat.el?.querySelectorAll('.zammad-chat-timestamp')).toHaveLength(1)
    })

    it('keeps the time and the sign that the agent types when it learns the state after a fast accept', async () => {
      await load()
      await open()

      accept()
      server.update({ message: agentMessage('Hello') })
      server.update({ typing: true })
      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }

      const shown = find('.zammad-chat-body').innerHTML

      await vi.advanceTimersByTimeAsync(1_000)

      expect(server.runs('chatVisitorState')).toHaveLength(2)
      expect(find('.zammad-chat-body').innerHTML).toBe(shown)
      expect(find('.zammad-chat-timestamp')).toBeInTheDocument()
      expect(find('.zammad-chat-message--typing')).toBeInTheDocument()
    })

    it('reports that the connection is lost when the session cannot be started', async () => {
      const onError = vi.fn()

      await load({ onError })

      vi.mocked(GraphqlCable.prototype.execute).mockRejectedValue(new Error('no answer'))

      find('.js-chat-open').click()

      await settle()

      expect(onError).toHaveBeenCalledExactlyOnceWith('Connection lost...')
      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-status')).toHaveTextContent('Connection lost...')
      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(chat.el).toHaveClass('zammad-chat-is-open')
    })
  })

  describe('once an agent accepted', () => {
    const chatWithAgent = async (options: Record<string, unknown> = {}) => {
      await load(options)
      await open()

      accept()
    }

    it('shows the agent with name, avatar and online badge, and lets the visitor write', async () => {
      await chatWithAgent()

      expect(find('.zammad-chat-agent')).not.toHaveClass('zammad-chat-is-hidden')
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(find('.zammad-chat-agent-avatar')).toHaveAttribute('src', anna.avatar)
      expect(find('.zammad-chat-welcome')).toHaveClass('zammad-chat-is-hidden')
      expect(badge()).not.toHaveClass('zammad-chat-is-hidden')
      expect(badge()).toHaveTextContent('Online')
      expect(badge().dataset.status).toBe('online')
      expect(modal()).toBeEmptyDOMElement()
      expect(input()).toHaveAttribute('contenteditable', 'true')
      expect(document.activeElement).toBe(input())
    })

    it('chats in a browser that blocks the storage of the website, which only costs the reload', async () => {
      const storage = vi.spyOn(window, 'sessionStorage', 'get').mockImplementation(() => {
        throw new DOMException('The operation is insecure.', 'SecurityError')
      })

      await chatWithAgent()

      send('Hello')
      server.update({ message: agentMessage('Hi') })

      await settle()

      storage.mockRestore()

      expect(chat.state).toBe('online')
      expect(server.runs('chatVisitorMessageAdd')).toEqual([
        { sessionToken: 'visitor-token', content: 'Hello' },
      ])
      expect(chat.el?.querySelectorAll('.zammad-chat-message--customer')).toHaveLength(1)
      expect(chat.el?.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(1)
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
    })

    it('shows an agent without avatar by name only', async () => {
      await load()
      await open()

      server.update({ agent: { name: 'Anna Agent', avatar: null } })

      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(chat.el?.querySelector('.zammad-chat-agent-avatar')).toBeNull()
    })

    it('tells the website, with the agent and the token of the session', async () => {
      const onConnectionEstablished = vi.fn()

      await chatWithAgent({ onConnectionEstablished })

      expect(onConnectionEstablished).toHaveBeenCalledExactlyOnceWith({
        agent: anna,
        session_id: 'visitor-token',
      })
    })

    it('shows the messages of the agent, and that the agent types', async () => {
      await chatWithAgent()

      server.update({ typing: true })

      expect(chat.el?.querySelector('.zammad-chat-message--typing')).not.toBeNull()

      server.update({ message: agentMessage('How can I <b>help</b>?') })

      expect(chat.el?.querySelector('.zammad-chat-message--typing')).toBeNull()
      expect(find('.zammad-chat-message--agent .zammad-chat-message-body').innerHTML).toBe(
        'How can I <b>help</b>?',
      )
      expect(find('.zammad-chat-timestamp')).toHaveTextContent(/^Today \d\d:\d\d$/)
    })

    it('sends what the visitor wrote on Enter, and shows it at once', async () => {
      await chatWithAgent()

      write('My printer is on fire')

      const enter = pressEnter()

      await settle()

      expect(enter.defaultPrevented).toBe(true)
      expect(server.runs('chatVisitorMessageAdd')).toEqual([
        { sessionToken: 'visitor-token', content: 'My printer is on fire' },
      ])
      expect(find('.zammad-chat-message--customer')).toHaveTextContent('My printer is on fire')
      expect(input()).toBeEmptyDOMElement()
    })

    it('shows the own message once, although the server tells of it too', async () => {
      await chatWithAgent()

      send('Hi')

      server.update({
        message: { content: 'Hi', createdAt: '2026-01-05T09:00:00Z', fromAgent: false },
      })

      expect(chat.el?.querySelectorAll('.zammad-chat-message')).toHaveLength(1)
    })

    it('sends on the button as well', async () => {
      await chatWithAgent()

      write('Hi')
      find('.zammad-chat-controls').dispatchEvent(new Event('submit', { cancelable: true }))

      await settle()

      expect(server.runs('chatVisitorMessageAdd')).toHaveLength(1)
    })

    it('breaks the line on Shift and Enter, and leaves a word of an input method alone', async () => {
      await chatWithAgent()

      write('Hi')

      expect(pressEnter({ shiftKey: true }).defaultPrevented).toBe(false)
      expect(pressEnter({ isComposing: true }).defaultPrevented).toBe(false)

      await settle()

      expect(server.runs('chatVisitorMessageAdd')).toEqual([])
    })

    it('leaves a word alone that Safari confirms after the end of the input method', async () => {
      await chatWithAgent()

      write('こんにちは')

      const confirming = pressEnter({ isComposing: false, keyCode: 229 })

      await settle()

      expect(confirming.defaultPrevented).toBe(false)
      expect(server.runs('chatVisitorMessageAdd')).toEqual([])
      expect(input()).toHaveTextContent('こんにちは')

      pressEnter({ keyCode: 13 })

      await settle()

      expect(server.runs('chatVisitorMessageAdd')).toEqual([
        { sessionToken: 'visitor-token', content: 'こんにちは' },
      ])
      expect(input()).toBeEmptyDOMElement()
    })

    describe('formatting by keyboard', () => {
      let execCommand: Mock<(command: string) => boolean>

      const press = (init: KeyboardEventInit) => {
        const event = new KeyboardEvent('keydown', { cancelable: true, ...init })

        input().dispatchEvent(event)

        return event
      }

      beforeEach(async () => {
        execCommand = vi.fn(() => true)

        // jsdom has none.
        Object.defineProperty(document, 'execCommand', { configurable: true, value: execCommand })

        await chatWithAgent()
      })

      afterEach(() => {
        Reflect.deleteProperty(document, 'execCommand')
      })

      it.each([
        ['b', 'bold'],
        ['i', 'italic'],
        ['u', 'underline'],
        ['s', 'strikeThrough'],
      ])('formats on Ctrl and %s', (key, command) => {
        expect(press({ key, ctrlKey: true }).defaultPrevented).toBe(true)
        expect(execCommand).toHaveBeenCalledExactlyOnceWith(command)
      })

      it('formats on the command key of a Mac as well, whatever the case of the letter', () => {
        expect(press({ key: 'B', metaKey: true }).defaultPrevented).toBe(true)
        expect(execCommand).toHaveBeenCalledExactlyOnceWith('bold')
      })

      it.each<[string, KeyboardEventInit]>([
        ['without Ctrl or the command key', { key: 'b' }],
        ['with both of them', { key: 'b', ctrlKey: true, metaKey: true }],
        ['with Alt', { key: 'b', ctrlKey: true, altKey: true }],
        ['for another letter', { key: 'a', ctrlKey: true }],
      ])('leaves the key alone %s', (_, init) => {
        expect(press(init).defaultPrevented).toBe(false)
        expect(execCommand).not.toHaveBeenCalled()
      })
    })

    it('sends nothing for an empty message', async () => {
      await chatWithAgent()

      send(' <br> ')

      await settle()

      expect(server.runs('chatVisitorMessageAdd')).toEqual([])
      expect(chat.el?.querySelector('.zammad-chat-message')).toBeNull()
    })

    it('tells the agent that the visitor types, and keeps the unsent text', async () => {
      await chatWithAgent()

      write('My pri')
      write('My printer')

      expect(server.runs('chatVisitorTyping')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(window.sessionStorage.getItem(UNSENT_NAME)).toBe('My printer')

      pressEnter()

      expect(window.sessionStorage.getItem(UNSENT_NAME)).toBeNull()
    })

    it('tells the visitor that the agent transferred the chat', async () => {
      await chatWithAgent()

      server.update({ notice: 'Conversation is transferred into another chat. Please stay tuned.' })

      expect(find('.zammad-chat-status')).toHaveTextContent(
        'Conversation is transferred into another chat. Please stay tuned.',
      )
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
    })

    it('shows the next agent who accepts the transferred chat, and goes on with it', async () => {
      const onConnectionEstablished = vi.fn()

      await chatWithAgent({ inactiveTimeout: 2, onConnectionEstablished })

      server.update({ message: agentMessage('Hello') })
      server.update({ notice: 'Conversation is transferred into another chat. Please stay tuned.' })
      write('My pri')

      server.update({ agent: bert })

      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Bert Agent')
      expect(chat.el?.querySelector('.zammad-chat-agent-avatar')).toBeNull()
      expect(find('.zammad-chat-message--agent')).toHaveTextContent('Hello')
      expect(input()).toHaveTextContent('My pri')
      expect(onConnectionEstablished).toHaveBeenCalledOnce()

      await vi.advanceTimersByTimeAsync(120_000)

      expect(modal()).toHaveTextContent('your conversation with Bert Agent was closed.')
    })

    it('shows no notice of the server that is not meant for a visitor', async () => {
      await chatWithAgent()

      server.update({ notice: 'https://website.example.com/contact' })

      expect(chat.el?.querySelector('.zammad-chat-status')).toBeNull()
    })

    describe('pasting and dropping', () => {
      const paste = (data: { html?: string; text?: string; files?: File[] }) => {
        const event = new Event('paste', { cancelable: true })

        Object.defineProperty(event, 'clipboardData', {
          value: {
            items: (data.files ?? []).map((file) => ({
              kind: 'file',
              type: file.type,
              getAsFile: () => file,
            })),
            getData: (type: string) =>
              ({ 'text/html': data.html ?? '', 'text/plain': data.text ?? '' })[type] ?? '',
          },
        })

        input().dispatchEvent(event)

        return event
      }

      const drop = (files: File[]) => {
        const event = new Event('drop', { cancelable: true })

        Object.defineProperty(event, 'dataTransfer', { value: { files } })

        input().dispatchEvent(event)

        return event
      }

      const png = new File(['png'], 'screenshot.png', { type: 'image/png' })

      it('inserts pasted formatting cleaned', async () => {
        await chatWithAgent()

        const event = paste({
          html: '<p style="color:red"><b>Bold</b> <a href="https://example.com">link</a><img src="x" onerror="alert(1)"></p>',
          text: 'Bold link',
        })

        expect(event.defaultPrevented).toBe(true)
        expect(input().innerHTML).toBe('<p><b>Bold</b> link</p>')
        expect(window.sessionStorage.getItem(UNSENT_NAME)).toBe('<p><b>Bold</b> link</p>')
      })

      it('inserts pasted plain text with its lines, escaped', async () => {
        await chatWithAgent()

        paste({ text: 'one\n<b>two</b>' })

        expect(input().innerHTML).toBe('<div>one</div><div>&lt;b&gt;two&lt;/b&gt;</div>')
      })

      it('inserts a pasted image', async () => {
        await chatWithAgent()

        paste({ files: [png] })

        await settle()

        expect(input().querySelector('img')).toHaveAttribute('src', 'data:image/jpeg;base64,AAAA')
      })

      it('inserts the image a browser copies, whose markup holds nothing else', async () => {
        await chatWithAgent()

        paste({ files: [png], html: '<img src="https://example.com/a.png">' })

        await settle()

        expect(input().querySelector('img')).toHaveAttribute('src', 'data:image/jpeg;base64,AAAA')
      })

      it('inserts the image whose markup holds a non-breaking space and nothing else', async () => {
        await chatWithAgent()

        paste({
          files: [png],
          html: '<p><img src="file:///a.png"><o:p>&nbsp;</o:p></p>',
          text: '\u00a0',
        })

        await settle()

        expect(input().querySelector('img')).toHaveAttribute('src', 'data:image/jpeg;base64,AAAA')
      })

      it('inserts the text of a clipboard that holds a picture of it as well, as Office does', async () => {
        await chatWithAgent()

        paste({
          files: [png],
          html: '<table><tbody><tr><td>1</td><td>2</td></tr></tbody></table>',
          text: '1\t2',
        })

        await settle()

        expect(input().innerHTML).toBe(
          '<table><tbody><tr><td>1</td><td>2</td></tr></tbody></table>',
        )
        expect(input().querySelector('img')).toBeNull()
      })

      it('inserts a single line of plain text into the line it is pasted into', async () => {
        await chatWithAgent()

        const insertText = vi.fn(() => true)

        Object.defineProperty(document, 'execCommand', { configurable: true, value: insertText })

        paste({ text: 'one line' })

        Reflect.deleteProperty(document, 'execCommand')

        expect(insertText).toHaveBeenCalledExactlyOnceWith('insertText', false, 'one line')
      })

      it.each([
        ['refuses to insert it', () => false],
        ['cannot insert text at all', undefined],
      ])('keeps a pasted single line when the browser %s', async (_, execCommand) => {
        await chatWithAgent()

        Object.defineProperty(document, 'execCommand', { configurable: true, value: execCommand })

        paste({ text: 'one <b>line</b>' })

        Reflect.deleteProperty(document, 'execCommand')

        expect(input().innerHTML).toBe('<div>one &lt;b&gt;line&lt;/b&gt;</div>')
      })

      it('drops an image whose conversion ends after the chat did', async () => {
        await chatWithAgent()

        let finish = () => {}

        vi.mocked(convertImage).mockImplementationOnce(
          () =>
            new Promise((resolve) => {
              finish = () => resolve({ dataUrl: 'data:image/jpeg;base64,AAAA', width: 920 })
            }),
        )

        drop([png])
        server.update({ closedBy: 'Anna Agent' })
        finish()

        await settle()

        expect(input().querySelector('img')).toBeNull()
        expect(window.sessionStorage.getItem(UNSENT_NAME)).toBeNull()
      })

      it('drops an image whose conversion ends in the next chat', async () => {
        await chatWithAgent()

        let finish = () => {}

        vi.mocked(convertImage).mockImplementationOnce(
          () =>
            new Promise((resolve) => {
              finish = () => resolve({ dataUrl: 'data:image/jpeg;base64,AAAA', width: 920 })
            }),
        )

        drop([png])

        await closeWidget()
        await open()

        accept()
        finish()

        await settle()

        expect(input()).toHaveAttribute('contenteditable', 'true')
        expect(input().querySelector('img')).toBeNull()
        expect(window.sessionStorage.getItem(UNSENT_NAME)).toBeNull()
      })

      it('inserts the first dropped file when it is an image, and sends a message of it alone', async () => {
        await chatWithAgent()

        const event = drop([png, new File(['x'], 'second.png', { type: 'image/png' })])

        await settle()

        expect(event.defaultPrevented).toBe(true)
        expect(input().querySelectorAll('img')).toHaveLength(1)

        pressEnter()

        await settle()

        expect(server.runs('chatVisitorMessageAdd')).toEqual([
          { sessionToken: 'visitor-token', content: expect.stringContaining('<img') },
        ])
      })

      it('ignores a dropped file that is no image, and dropped text', async () => {
        await chatWithAgent()

        expect(
          drop([new File(['%PDF'], 'invoice.pdf', { type: 'application/pdf' })]).defaultPrevented,
        ).toBe(true)
        expect(drop([]).defaultPrevented).toBe(true)

        await settle()

        expect(input()).toBeEmptyDOMElement()
      })

      it('takes nothing while the visitor cannot write', async () => {
        await load()
        await open()

        paste({ text: 'Hello?' })
        drop([png])

        await settle()

        expect(input()).toBeEmptyDOMElement()
      })
    })

    it('tells the agent the page the visitor moves on to', async () => {
      await chatWithAgent()

      window.location.hash = '#pricing'
      window.dispatchEvent(new Event('hashchange'))

      expect(server.runs('chatVisitorPageChange')).toEqual([
        { sessionToken: 'visitor-token', url: expect.stringMatching(/#pricing$/) },
      ])
    })

    it('tells the server when the page is left, and that the visitor is back from its cache', async () => {
      await chatWithAgent()

      window.dispatchEvent(new Event('pagehide'))

      expect(server.runs('chatVisitorLeave')).toEqual([{ sessionToken: 'visitor-token' }])

      const beats = server.runs('chatVisitorHeartbeat').length

      window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))

      expect(server.runs('chatVisitorHeartbeat')).toHaveLength(beats + 1)
    })
  })

  describe('inactive visitor', () => {
    const chatWithAgent = async () => {
      await load({ inactiveTimeout: 2 })
      await open()

      accept()
    }

    it('ends the session after the inactive time, with a notice that names the agent', async () => {
      await chatWithAgent()

      await vi.advanceTimersByTimeAsync(119_000)

      expect(modal()).toBeEmptyDOMElement()

      await vi.advanceTimersByTimeAsync(1_000)

      expect(modal()).toHaveTextContent(
        "Since you didn't respond in the last 2 minutes your conversation with Anna Agent was closed.",
      )
      expect(modal().querySelector('.js-restart')).toHaveTextContent('Start new conversation')
      expect(server.runs('chatVisitorEnd')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()

      modal().querySelector<HTMLElement>('.js-restart')?.click()

      expect(reload).toHaveBeenCalledOnce()
    })

    it.each([
      ['types', () => write('Hm')],
      ['sends a message', () => send('Hi')],
      ['gets a message', () => server.update({ message: agentMessage('Hello') })],
    ])('starts the inactive time anew when the visitor %s', async (_, act) => {
      await chatWithAgent()

      await vi.advanceTimersByTimeAsync(100_000)

      act()

      await vi.advanceTimersByTimeAsync(100_000)

      expect(modal()).toBeEmptyDOMElement()

      await vi.advanceTimersByTimeAsync(20_000)

      expect(modal()).toHaveTextContent("Since you didn't respond")
    })

    it('no longer counts the inactive time while it waits for who closed the chat', async () => {
      const onSessionClosed = vi.fn()

      await load({ inactiveTimeout: 2, onSessionClosed })
      await open()

      accept()

      await vi.advanceTimersByTimeAsync(118_000)

      server.handlers?.disconnected?.()
      server.sessionState = undefined

      await subscribe(true)
      await vi.advanceTimersByTimeAsync(2_000)

      server.update({ closedBy: 'Anna Agent' })

      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-body')).toHaveTextContent('Chat closed by Anna Agent')
      expect(server.runs('chatVisitorEnd')).toEqual([])
      expect(onSessionClosed).toHaveBeenCalledOnce()
    })

    it('counts no inactive time for a message of the agent that arrives while it waits for who closed the chat', async () => {
      const onSessionClosed = vi.fn()

      // Shorter than the wait, so that a restarted inactive time would end it first.
      await load({ inactiveTimeout: 0.02, onSessionClosed })
      await open()

      accept()

      server.handlers?.disconnected?.()
      server.sessionState = undefined

      await subscribe(true)

      server.update({ message: agentMessage('Goodbye') })

      await vi.advanceTimersByTimeAsync(2_000)

      server.update({ closedBy: 'Anna Agent' })

      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-body')).toHaveTextContent('Goodbye')
      expect(find('.zammad-chat-body')).toHaveTextContent('Chat closed by Anna Agent')
      expect(server.runs('chatVisitorEnd')).toEqual([])
      expect(onSessionClosed).toHaveBeenCalledOnce()
    })

    it('returns to the collapsed start when the widget is closed after the notice', async () => {
      await chatWithAgent()

      await vi.advanceTimersByTimeAsync(120_000)
      await closeWidget()

      expect(chat.el).not.toHaveClass('zammad-chat-is-open')
      expect(find('.zammad-chat-welcome')).not.toHaveClass('zammad-chat-is-hidden')
      expect(find('.zammad-chat-agent')).toHaveClass('zammad-chat-is-hidden')
      expect(badge()).toHaveClass('zammad-chat-is-hidden')
      expect(modal()).toHaveTextContent('Connecting')
      expect(chat.state).toBe('online')
      expect(server.runs('chatVisitorEnd')).toHaveLength(1)
    })
  })

  describe('the end of the chat', () => {
    const chatWithAgent = async (options: Record<string, unknown> = {}) => {
      await load(options)
      await open()

      accept()
    }

    it('closes the session for the agent as well when the visitor closes the widget', async () => {
      const onCloseAnimationEnd = vi.fn()

      await chatWithAgent({ onCloseAnimationEnd })

      write('Unsent')

      await closeWidget()

      expect(server.runs('chatVisitorEnd')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(window.sessionStorage.getItem(UNSENT_NAME)).toBeNull()
      expect(onCloseAnimationEnd).toHaveBeenCalledOnce()
      expect(find('.zammad-chat-body')).toBeEmptyDOMElement()
      expect(input()).toBeEmptyDOMElement()
    })

    it('asks nothing anew when the website destroys the widget once it is closed', async () => {
      const onReady = vi.fn()

      await chatWithAgent({ onReady, onCloseAnimationEnd: () => chat.destroy({ remove: true }) })
      await closeWidget()

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(server.names().at(-1)).toBe('chatVisitorEnd')
      expect(onReady).toHaveBeenCalledOnce()
    })

    it('still tells the server that the page is left while the end is on its way', async () => {
      await chatWithAgent()

      const execute = vi.mocked(GraphqlCable.prototype.execute)
      const answer = execute.getMockImplementation() as NonNullable<
        ReturnType<typeof execute.getMockImplementation>
      >

      execute.mockImplementation((query, variables) =>
        query.includes('chatVisitorEnd') ? new Promise(() => {}) : answer(query, variables),
      )

      await closeWidget()

      window.dispatchEvent(new Event('pagehide'))

      expect(server.runs('chatVisitorLeave')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(server.unsubscribe).not.toHaveBeenCalled()
    })

    it('asks Zammad anew once it is closed, and starts another chat from there', async () => {
      const onReady = vi.fn()

      await chatWithAgent({ onReady })
      await closeWidget()

      expect(server.names().slice(-2)).toEqual(['chatVisitorEnd', 'chatVisitorState'])
      expect(server.runs('chatVisitorState').at(-1)).toEqual({
        topicId: 7,
        sessionToken: undefined,
      })
      expect(onReady).toHaveBeenCalledTimes(2)

      server.token = 'second-token'

      await open()

      expect(server.runs('chatVisitorStart')).toHaveLength(2)
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('second-token')
    })

    describe.each([
      ['with no duration', 'transition-duration: 0s'],
      ['for every property', 'transition-property: none; transition-duration: 0.5s'],
    ])('on a website whose CSS switches the animation off %s', (_, declarations) => {
      let style: HTMLStyleElement

      beforeEach(() => {
        style = document.createElement('style')
        style.textContent = `.zammad-chat { ${declarations} }`

        document.head.append(style)
      })

      afterEach(() => {
        style.remove()
      })

      it('is open with no end of an animation to wait for', async () => {
        const onOpenAnimationEnd = vi.fn()

        await load({ onOpenAnimationEnd })

        find('.js-chat-open').click()

        expect(onOpenAnimationEnd).toHaveBeenCalledOnce()
        expect(chat.el?.classList).not.toContain('zammad-chat--animate')
      })

      it('is closed with no end of an animation to wait for, and asks Zammad anew', async () => {
        const onCloseAnimationEnd = vi.fn()

        await load({ onCloseAnimationEnd })
        await open()

        find('.js-chat-toggle').click()

        await settle()

        expect(chat.isOpen).toBe(false)
        expect(server.names().slice(-2)).toEqual(['chatVisitorEnd', 'chatVisitorState'])

        chat.el?.dispatchEvent(new Event('transitionend'))

        expect(onCloseAnimationEnd).toHaveBeenCalledOnce()
      })
    })

    it('waits for the answer of Zammad when opened again at once, and starts nothing without an agent', async () => {
      const onError = vi.fn()

      await chatWithAgent({ onError })

      server.state = { state: 'offline' }

      find('.js-chat-toggle').click()
      chat.el?.dispatchEvent(new Event('transitionend'))
      find('.js-chat-open').click()

      expect(chat.isOpen).toBe(false)

      await settle()

      expect(server.runs('chatVisitorStart')).toHaveLength(1)
      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(onError).toHaveBeenCalledExactlyOnceWith('Zammad Chat: No agent online')
    })

    it('removes itself when no agent is left by then', async () => {
      const onError = vi.fn()

      await chatWithAgent({ onError })

      server.state = { state: 'offline' }

      await closeWidget()

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(onError).toHaveBeenCalledExactlyOnceWith('Zammad Chat: No agent online')
    })

    it('closes a session that was still being started when the widget is closed', async () => {
      const execute = vi.mocked(GraphqlCable.prototype.execute)
      const answer = execute.getMockImplementation() as typeof execute
      let answerStart = () => {}

      execute.mockImplementation(async (query, variables) => {
        if (query.includes('chatVisitorStart')) {
          await new Promise<void>((resolve) => {
            answerStart = resolve
          })
        }

        return answer(query, variables) as never
      })

      await load()

      find('.js-chat-open').click()

      await settle()
      await closeWidget()

      expect(server.runs('chatVisitorEnd')).toEqual([])

      answerStart()

      await settle()

      expect(server.names().slice(-2)).toEqual(['chatVisitorEnd', 'chatVisitorState'])
      expect(server.runs('chatVisitorEnd')).toEqual([{ sessionToken: 'visitor-token' }])
      expect(server.runs('chatVisitorSessionUpdates')).toEqual([])
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
    })

    it('starts no session for a widget that is closed before it asked for one', async () => {
      await load()

      find('.js-chat-open').click()

      await closeWidget()

      expect(server.runs('chatVisitorStart')).toEqual([])
      expect(server.runs('chatVisitorEnd')).toEqual([])
    })

    it.each(['closedBy', 'leftBy'])(
      'shows who closed the chat and takes no more messages for %s',
      async (field) => {
        const onSessionClosed = vi.fn()

        await chatWithAgent({ onSessionClosed })

        server.update({ typing: true })
        server.update({ [field]: 'Anna <Agent>' })

        expect(find('.zammad-chat-status')).toHaveTextContent('Chat closed by Anna <Agent>')
        expect(chat.el?.querySelector('.zammad-chat-message--typing')).toBeNull()
        expect(input()).toHaveAttribute('contenteditable', 'false')
        expect(find('.zammad-chat-send')).toBeDisabled()
        expect(badge()).toHaveTextContent('Offline')
        expect(badge().dataset.status).toBe('offline')
        expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
        expect(server.unsubscribe).toHaveBeenCalledOnce()
        expect(server.runs('chatVisitorEnd')).toEqual([])
        expect(onSessionClosed).toHaveBeenCalledExactlyOnceWith({
          session_id: 'visitor-token',
          realname: 'Anna <Agent>',
        })

        send('Hello?')

        await settle()

        expect(server.runs('chatVisitorMessageAdd')).toEqual([])
      },
    )

    it.each(['closedBy', 'leftBy'])(
      'apologizes as after the waiting list time for %s while the visitor waits',
      async (field) => {
        const onSessionClosed = vi.fn()

        await load({ onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(10_000)

        server.update({ [field]: 'System' })

        expect(modal()).toHaveTextContent('We are sorry, it is taking longer than expected')
        expect(modal().querySelector('.js-restart')).toHaveTextContent('Start new conversation')
        expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
        expect(server.unsubscribe).toHaveBeenCalledOnce()
        expect(server.runs('chatVisitorEnd')).toEqual([])
        expect(chat.state).toBe('offline')
        expect(onSessionClosed).toHaveBeenCalledExactlyOnceWith({
          session_id: 'visitor-token',
          realname: 'System',
        })

        modal().querySelector<HTMLElement>('.js-restart')?.click()

        expect(reload).toHaveBeenCalledOnce()
      },
    )

    it('names who closed the chat when the state tells first that it is over', async () => {
      const onSessionClosed = vi.fn()

      await chatWithAgent({ onSessionClosed })

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)

      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(badge()).toHaveTextContent('Offline')
      expect(server.unsubscribe).not.toHaveBeenCalled()

      await vi.advanceTimersByTimeAsync(2_000)

      server.update({ closedBy: 'Anna Agent' })

      expect(find('.zammad-chat-status')).toHaveTextContent('Chat closed by Anna Agent')
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(onSessionClosed).toHaveBeenCalledExactlyOnceWith({
        session_id: 'visitor-token',
        realname: 'Anna Agent',
      })
    })

    it('ends a chat the state tells is over without a word when nobody names who closed it', async () => {
      await chatWithAgent()

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)

      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('visitor-token')

      await vi.advanceTimersByTimeAsync(3_000)

      expect(chat.el?.querySelector('.zammad-chat-status')).toBeNull()
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(chat.state).toBe('offline')
    })

    it('starts the next chat untouched by the wait for who closed the last one', async () => {
      await chatWithAgent()

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)

      await closeWidget()

      server.token = 'second-token'

      await open()

      accept()

      await vi.advanceTimersByTimeAsync(3_000)

      expect(input()).toHaveAttribute('contenteditable', 'true')
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('second-token')
      expect(badge()).toHaveTextContent('Online')
    })

    it('closes a chat it knows is over without asking Zammad to end it', async () => {
      await chatWithAgent()

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)
      await closeWidget()

      expect(server.runs('chatVisitorEnd')).toEqual([])
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(server.names().at(-1)).toBe('chatVisitorState')
      expect(server.runs('chatVisitorState').at(-1)).toEqual({
        topicId: 7,
        sessionToken: undefined,
      })
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
    })

    it('waits once for who closed the chat, however often it learns that it is over', async () => {
      await chatWithAgent()

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)

      server.handlers?.disconnected?.()

      await subscribe(true)
      await closeWidget()
      await vi.advanceTimersByTimeAsync(3_000)

      expect(chat.state).toBe('online')
      expect(server.names().at(-1)).toBe('chatVisitorState')
    })

    it('says nothing of a connection lost while it waits for who closed the chat', async () => {
      await chatWithAgent()

      server.sessionState = undefined

      await vi.advanceTimersByTimeAsync(1_000)

      server.handlers?.disconnected?.()

      expect(badge()).toHaveTextContent('Offline')
      expect(chat.el?.querySelector('.zammad-chat-status')).toBeNull()

      await vi.advanceTimersByTimeAsync(3_000)

      expect(chat.el?.querySelector('.zammad-chat-status')).toBeNull()
      expect(server.unsubscribe).toHaveBeenCalledOnce()
    })

    describe('of a visitor who still waits', () => {
      let onSessionClosed: Mock

      beforeEach(() => {
        onSessionClosed = vi.fn()
      })

      const expectClosedBySystem = () => {
        expect(modal()).toHaveTextContent('We are sorry, it is taking longer than expected')
        expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
        expect(server.unsubscribe).toHaveBeenCalledOnce()
        expect(server.runs('chatVisitorEnd')).toEqual([])
        expect(onSessionClosed).toHaveBeenCalledExactlyOnceWith({
          session_id: 'visitor-token',
          realname: 'System',
        })
      }

      it('tells the website who closed the chat when the state tells first that it is over', async () => {
        await load({ onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(10_000)

        server.handlers?.disconnected?.()
        server.sessionState = undefined

        await subscribe(true)

        expect(modal()).toHaveTextContent('You are on waiting list position 2.')
        expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('visitor-token')

        await vi.advanceTimersByTimeAsync(2_000)

        server.update({ closedBy: 'System' })

        expectClosedBySystem()
      })

      it('no longer counts the waiting list time while it waits for who closed the chat', async () => {
        await load({ waitingListTimeout: 2, onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(10_000 + 119_000)

        sessionNotFound()

        await vi.advanceTimersByTimeAsync(2_000)

        server.update({ closedBy: 'System' })

        expectClosedBySystem()
      })

      it('counts no waiting list time anew for a place that arrives while it waits for who closed the chat', async () => {
        // Shorter than the wait, so that a restarted waiting list time would end it first.
        await load({ waitingListTimeout: 0.02, onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(10_000)

        sessionNotFound()
        server.update({ position: 1 })

        await vi.advanceTimersByTimeAsync(2_000)

        expect(modal()).toHaveTextContent('You are on waiting list position 2.')

        server.update({ closedBy: 'System' })

        expectClosedBySystem()
      })

      it('shows no waiting list that is due while it waits for who closed the chat', async () => {
        await load({ waitingListTimeout: 0.02, onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(9_000)

        sessionNotFound()

        await vi.advanceTimersByTimeAsync(2_500)

        expect(modal()).toHaveTextContent('Connecting')

        server.update({ closedBy: 'System' })

        expectClosedBySystem()
      })

      it('lets nobody write when the accept arrives after the end of the chat', async () => {
        const onConnectionEstablished = vi.fn()

        await load({ onSessionClosed, onConnectionEstablished })
        await open()

        sessionNotFound()
        accept()

        expect(input()).toHaveAttribute('contenteditable', 'false')
        expect(find('.zammad-chat-agent')).not.toHaveTextContent('Anna Agent')
        expect(onConnectionEstablished).not.toHaveBeenCalled()

        server.update({ closedBy: 'Anna Agent' })

        expect(modal()).toHaveTextContent('We are sorry, it is taking longer than expected')
        expect(onSessionClosed).toHaveBeenCalledExactlyOnceWith({
          session_id: 'visitor-token',
          realname: 'Anna Agent',
        })
      })

      it('stays on the page when the idle time is over while it waits for who closed the chat', async () => {
        const style = document.createElement('style')

        // The widget still slides open when the end is learned.
        style.textContent = '.zammad-chat { transition-duration: 0.5s }'
        document.head.append(style)
        onTestFinished(() => style.remove())

        await load({ idleTimeout: 1, onSessionClosed })

        await vi.advanceTimersByTimeAsync(59_700)

        find('.js-chat-open').click()

        await settle()

        server.confirmSubscription()

        await vi.advanceTimersByTimeAsync(200)

        sessionNotFound()

        await vi.advanceTimersByTimeAsync(150)

        server.update({ closedBy: 'System' })

        expect(chat.el).toBeInTheDocument()
        expectClosedBySystem()
      })

      it('asks no more for the state once it knows who closed the chat', async () => {
        await load({ onSessionClosed })
        await open()

        await vi.advanceTimersByTimeAsync(10_000)

        sessionNotFound()

        const answerState = server.holdState()

        // Each asks for the state, since the visitor has no agent yet.
        server.update({ typing: true })
        server.update({ message: agentMessage('Hello') })

        await settle()

        const asked = server.runs('chatVisitorState').length

        server.update({ closedBy: 'System' })
        answerState()

        await settle()

        expect(server.runs('chatVisitorState')).toHaveLength(asked)
        expectClosedBySystem()
      })

      it('closes a chat it knows is over without asking Zammad to end it', async () => {
        await load({ onSessionClosed })
        await open()

        sessionNotFound()

        await closeWidget()

        expect(server.runs('chatVisitorEnd')).toEqual([])
        expect(server.unsubscribe).toHaveBeenCalledOnce()
        expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      })
    })

    it('opens for another chat as soon as Zammad answered, when asked to while it still asks', async () => {
      await chatWithAgent()

      server.update({ closedBy: 'Anna Agent' })

      find('.js-chat-toggle').click()
      chat.el?.dispatchEvent(new Event('transitionend'))
      find('.js-chat-open').click()

      expect(chat.isOpen).toBe(false)

      await settle()

      expect(chat.isOpen).toBe(true)
      expect(server.runs('chatVisitorStart')).toHaveLength(2)
    })

    it('no longer counts the inactive time of a chat that the agent closed', async () => {
      await chatWithAgent({ inactiveTimeout: 2 })

      server.update({ closedBy: 'Anna Agent' })

      await vi.advanceTimersByTimeAsync(300_000)

      expect(modal()).toBeEmptyDOMElement()
    })
  })

  describe('a chat that goes on after the page was loaded', () => {
    beforeEach(() => {
      window.sessionStorage.setItem(TOKEN_NAME, 'stored-token')
    })

    it('asks for the session of the stored token', async () => {
      await load()

      expect(server.runs('chatVisitorState')).toEqual([
        { topicId: 7, sessionToken: 'stored-token' },
      ])
    })

    it('goes on with nothing when the website destroys the widget once it is ready', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }

      await load({ onReady: () => chat.destroy({ remove: true }) })
      await vi.advanceTimersByTimeAsync(120_000)

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(server.names()).toEqual(['chatVisitorState', 'chatVisitorSessionUpdates'])
      expect(server.unsubscribe).toHaveBeenCalledOnce()
    })

    it('goes on with the chat when the website opens the widget once it is ready', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }

      await load({ onReady: () => chat.open() })

      expect(server.runs('chatVisitorStart')).toEqual([])
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('stored-token')
      expect(chat.isOpen).toBe(true)
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(find('.zammad-chat-message--agent')).toHaveTextContent('Hello')
    })

    it('opens at once with the agent, what was said and what was not sent yet', async () => {
      const onConnectionEstablished = vi.fn()
      const onOpenAnimationEnd = vi.fn()

      window.sessionStorage.setItem(UNSENT_NAME, 'My pri')

      server.sessionState = {
        state: 'running',
        agent: anna,
        messages: [
          agentMessage('Hello'),
          { content: 'Hi', createdAt: '2026-01-05T09:01:00Z', fromAgent: false },
        ],
      }

      await load({ onConnectionEstablished, onOpenAnimationEnd })

      expect(chat.isOpen).toBe(true)
      expect(chat.el).toHaveClass('zammad-chat-is-open', 'zammad-chat-is-shown')
      expect(chat.el).not.toHaveClass('zammad-chat--animate')
      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(
        [...find('.zammad-chat-body').children].map((message) => message.textContent?.trim()),
      ).toEqual(['Hello', 'Hi'])
      expect(input()).toHaveTextContent('My pri')
      expect(onOpenAnimationEnd).toHaveBeenCalledOnce()
      expect(onConnectionEstablished).toHaveBeenCalledExactlyOnceWith({
        agent: anna,
        session_id: 'stored-token',
      })
      expect(server.runs('chatVisitorStart')).toEqual([])
      expect(GraphqlCable.prototype.close).not.toHaveBeenCalled()
    })

    it.each(['running', 'waiting'] as const)(
      'scrolls the conversation to the bottom after opening a %s chat',
      async (state) => {
        server.sessionState = { state, agent: anna, messages: [agentMessage('Latest message')] }

        const height = vi
          .spyOn(HTMLElement.prototype, 'scrollHeight', 'get')
          .mockImplementation(function (this: HTMLElement) {
            return this.closest('.zammad-chat-is-open') ? 1_000 : 0
          })

        await load()

        height.mockRestore()

        expect(find('.zammad-chat-body').scrollTop).toBe(1_000)
      },
    )

    it('subscribes again and tells the agent the page it goes on with', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [] }

      await load()
      await subscribe()

      expect(server.runs('chatVisitorSessionUpdates')).toEqual([{ sessionToken: 'stored-token' }])
      expect(server.runs('chatVisitorPageChange')).toEqual([
        { sessionToken: 'stored-token', url: window.location.href },
      ])
      expect(server.runs('chatVisitorHeartbeat')).toHaveLength(1)
    })

    it('shows a message once that arrived while it asked for the state', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [] }

      await load()

      server.confirmSubscription()
      server.update({ message: agentMessage('Hello') })
      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }

      await vi.advanceTimersByTimeAsync(1_000)

      server.update({ message: agentMessage('Hello') })

      expect(chat.el?.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(1)
    })

    it('keeps a message of the agent that arrived after the server read the state it asked for', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [] }

      await load()

      const answerState = server.holdState()

      await subscribe()

      server.update({ message: agentMessage('Hello') })

      answerState()

      await settle()

      expect(
        [...find('.zammad-chat-body').querySelectorAll('.zammad-chat-message--agent')].map(
          (message) => message.textContent?.trim(),
        ),
      ).toEqual(['Hello'])
    })

    it('keeps a message the visitor sent while it asked for the state', async () => {
      server.sessionState = { state: 'running', agent: anna, messages: [agentMessage('Hello')] }

      await load()

      const answerState = server.holdState()

      await subscribe()

      send('My printer is on fire')

      answerState()

      await settle()

      expect(
        [...find('.zammad-chat-body').querySelectorAll('.zammad-chat-message')].map((message) =>
          message.textContent?.trim(),
        ),
      ).toEqual(['Hello', 'My printer is on fire'])
      expect(server.runs('chatVisitorMessageAdd')).toEqual([
        { sessionToken: 'stored-token', content: 'My printer is on fire' },
      ])
    })

    it('shows the place on the waiting list at once, and waits the whole waiting list time again', async () => {
      server.sessionState = { state: 'waiting', position: 4 }

      await load({ waitingListTimeout: 2 })

      expect(chat.isOpen).toBe(true)
      expect(modal()).toHaveTextContent('You are on waiting list position 4.')

      await vi.advanceTimersByTimeAsync(119_000)

      expect(modal()).toHaveTextContent('You are on waiting list position 4.')

      await vi.advanceTimersByTimeAsync(1_000)

      expect(modal()).toHaveTextContent('We are sorry')
      expect(server.runs('chatVisitorEnd')).toEqual([{ sessionToken: 'stored-token' }])
    })

    describe('with a chat the agent transferred, which waits for the next one', () => {
      beforeEach(() => {
        server.sessionState = {
          state: 'waiting',
          position: 1,
          agent: anna,
          messages: [
            agentMessage('Hello'),
            { content: 'Hi', createdAt: '2026-01-05T09:01:00Z', fromAgent: false },
          ],
        }
      })

      it('goes on with the conversation instead of the waiting list', async () => {
        window.sessionStorage.setItem(UNSENT_NAME, 'My pri')

        await load()
        await subscribe()

        expect(modal()).toBeEmptyDOMElement()
        expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
        expect(
          [...find('.zammad-chat-body').children].map((message) => message.textContent?.trim()),
        ).toEqual(['Hello', 'Hi'])
        expect(input()).toHaveAttribute('contenteditable', 'true')
        expect(input()).toHaveTextContent('My pri')

        send('Are you still there?')

        await settle()

        expect(server.runs('chatVisitorMessageAdd')).toEqual([
          { sessionToken: 'stored-token', content: 'Are you still there?' },
        ])
      })

      // The next agent's accept of a conversation under way starts nothing anew.
      it('keeps the chat of the next agent past the waiting list time', async () => {
        await load({ waitingListTimeout: 2 })
        await subscribe()

        await vi.advanceTimersByTimeAsync(120_000)

        server.update({ message: agentMessage('Hello, Bert here.', '2026-01-05T09:05:00Z') })

        expect(modal()).toBeEmptyDOMElement()
        expect(find('.zammad-chat-message--agent:last-child')).toHaveTextContent(
          'Hello, Bert here.',
        )
        expect(server.runs('chatVisitorEnd')).toEqual([])
      })
    })

    it('forgets the token of a session that is over, and starts as without one', async () => {
      window.sessionStorage.setItem(UNSENT_NAME, 'My pri')

      await load()

      expect(chat.isOpen).toBe(false)
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(window.sessionStorage.getItem(UNSENT_NAME)).toBeNull()
      expect(GraphqlCable.prototype.close).toHaveBeenCalledOnce()
    })
  })

  describe('a lost connection', () => {
    const chatWithAgent = async (options: Record<string, unknown> = {}) => {
      await load(options)
      await open()

      accept()

      server.sessionState = { state: 'running', agent: anna, messages: [] }
    }

    it('says so and takes no messages until it is back', async () => {
      await chatWithAgent()

      server.handlers?.disconnected?.()
      server.handlers?.disconnected?.()

      expect(chat.el?.querySelectorAll('.zammad-chat-status')).toHaveLength(1)
      expect(find('.zammad-chat-status')).toHaveTextContent('Connection lost')
      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(badge()).toHaveTextContent('Connecting')
      expect(badge().dataset.status).toBe('connecting')
    })

    it('catches up on what was said meanwhile, and goes on', async () => {
      const onConnectionReestablished = vi.fn()

      await chatWithAgent({ onConnectionReestablished })

      send('Hi')
      server.handlers?.disconnected?.()
      server.sessionState = {
        state: 'running',
        agent: anna,
        messages: [
          { content: 'Hi', createdAt: '2026-01-05T09:00:00Z', fromAgent: false },
          agentMessage('Are you still there?', '2026-01-05T09:00:30Z'),
        ],
      }

      await subscribe(true)

      expect(
        [...find('.zammad-chat-body').querySelectorAll('.zammad-chat-message')].map((message) =>
          message.textContent?.trim(),
        ),
      ).toEqual(['Hi', 'Are you still there?'])
      expect(
        [...find('.zammad-chat-body').querySelectorAll('.zammad-chat-status')].map((status) =>
          status.textContent?.trim(),
        ),
      ).toEqual(['Connection lost', 'Connection re-established'])
      expect(input()).toHaveAttribute('contenteditable', 'true')
      expect(badge()).toHaveTextContent('Online')
      expect(onConnectionReestablished).toHaveBeenCalledOnce()
    })

    it('reports nothing to the website for the first subscription of a chat', async () => {
      const onConnectionReestablished = vi.fn()

      await chatWithAgent({ onConnectionReestablished })

      expect(onConnectionReestablished).not.toHaveBeenCalled()
      expect(chat.el?.querySelector('.zammad-chat-status')).toBeNull()
    })

    it('stays closed for messages when the chat ended meanwhile', async () => {
      const onConnectionReestablished = vi.fn()

      await chatWithAgent({ onConnectionReestablished })

      server.handlers?.disconnected?.()
      server.sessionState = undefined

      await subscribe(true)

      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(badge()).toHaveTextContent('Offline')

      await vi.advanceTimersByTimeAsync(3_000)

      expect(chat.el?.querySelectorAll('.zammad-chat-status')).toHaveLength(1)
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(onConnectionReestablished).not.toHaveBeenCalled()
    })

    it('stays closed for messages when the state read before the end arrives after it', async () => {
      const onConnectionReestablished = vi.fn()

      await chatWithAgent({ onConnectionReestablished })

      server.handlers?.disconnected?.()
      server.sessionState = {
        state: 'running',
        agent: anna,
        messages: [agentMessage('Are you still there?', '2026-01-05T09:00:30Z')],
      }

      const answerState = server.holdState()

      await subscribe(true)

      // The agent closes the chat meanwhile, and the heartbeat learns of it first.
      sessionNotFound()

      answerState()

      await settle()

      expect(find('.zammad-chat-message--agent')).toHaveTextContent('Are you still there?')
      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(badge()).toHaveTextContent('Offline')
      expect(
        [...find('.zammad-chat-body').querySelectorAll('.zammad-chat-status')].map((status) =>
          status.textContent?.trim(),
        ),
      ).toEqual(['Connection lost'])
      expect(onConnectionReestablished).not.toHaveBeenCalled()
    })

    it('shows the agent who accepted the chat meanwhile, after another one transferred it', async () => {
      await chatWithAgent()

      server.handlers?.disconnected?.()
      server.sessionState = {
        state: 'running',
        agent: bert,
        messages: [
          agentMessage('Hello'),
          agentMessage('Hello, Bert here.', '2026-01-05T09:05:00Z'),
        ],
      }

      await subscribe(true)

      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Bert Agent')
      expect(chat.el?.querySelector('.zammad-chat-agent-avatar')).toBeNull()
      expect(chat.el?.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(2)
      expect(input()).toHaveAttribute('contenteditable', 'true')
    })

    it('leaves the header alone while the agent stays the same', async () => {
      await chatWithAgent()

      const avatar = find('.zammad-chat-agent-avatar')

      server.handlers?.disconnected?.()

      await subscribe(true)

      expect(find('.zammad-chat-agent-avatar')).toBe(avatar)
    })

    it('lets the visitor write again when the agent transferred the chat meanwhile', async () => {
      const onConnectionReestablished = vi.fn()

      await chatWithAgent({ onConnectionReestablished })

      server.handlers?.disconnected?.()
      server.sessionState = { state: 'waiting', position: 1 }

      await subscribe(true)

      expect(input()).toHaveAttribute('contenteditable', 'true')
      expect(badge()).toHaveTextContent('Online')
      expect(find('.zammad-chat-status:last-child')).toHaveTextContent('Connection re-established')
      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(onConnectionReestablished).toHaveBeenCalledOnce()

      // The next agent's accept of a conversation under way starts nothing anew.
      server.update({ message: agentMessage('Hello, Bert here.') })
      send('Hi Bert')

      await settle()

      expect(server.runs('chatVisitorMessageAdd')).toEqual([
        { sessionToken: 'visitor-token', content: 'Hi Bert' },
      ])
    })

    it('shows what the agent wrote before transferring the chat meanwhile', async () => {
      await chatWithAgent()

      server.update({ message: agentMessage('Hello') })
      server.handlers?.disconnected?.()
      server.sessionState = {
        state: 'waiting',
        position: 1,
        agent: anna,
        messages: [agentMessage('Hello'), agentMessage('I hand you over to Bert.')],
      }

      await subscribe(true)

      expect(
        [...(chat.el?.querySelectorAll('.zammad-chat-message--agent') ?? [])].map((message) =>
          message.textContent.trim(),
        ),
      ).toEqual(['Hello', 'I hand you over to Bert.'])
      expect(find('.zammad-chat-status:last-child')).toHaveTextContent('Connection re-established')
      expect(input()).toHaveAttribute('contenteditable', 'true')
    })

    it('lets the visitor write again once the state is answered that the server first left open', async () => {
      await chatWithAgent()

      server.handlers?.disconnected?.()

      vi.mocked(GraphqlCable.prototype.execute).mockRejectedValueOnce(
        new Error('no answer from the server'),
      )

      await subscribe(true)

      expect(input()).toHaveAttribute('contenteditable', 'false')
      expect(badge()).toHaveTextContent('Connecting')

      await vi.advanceTimersByTimeAsync(5_000)

      expect(input()).toHaveAttribute('contenteditable', 'true')
      expect(badge()).toHaveTextContent('Online')
      expect(find('.zammad-chat-status:last-child')).toHaveTextContent('Connection re-established')
    })

    it('goes on waiting without a word while the visitor is on the waiting list', async () => {
      await load()
      await open()

      await vi.advanceTimersByTimeAsync(10_000)

      server.handlers?.disconnected?.()
      server.sessionState = { state: 'waiting', position: 1 }

      await subscribe(true)

      expect(modal()).toHaveTextContent('You are on waiting list position 1.')
      expect(find('.zammad-chat-body')).toBeEmptyDOMElement()
    })

    // The next agent's accept of a conversation under way starts nothing anew.
    it('goes on with the conversation of a chat that was accepted and transferred meanwhile', async () => {
      await load({ waitingListTimeout: 2 })
      await open()

      await vi.advanceTimersByTimeAsync(10_000)

      server.handlers?.disconnected?.()
      server.sessionState = {
        state: 'waiting',
        position: 1,
        agent: anna,
        messages: [agentMessage('Hello')],
      }

      await subscribe(true)

      expect(modal()).toBeEmptyDOMElement()
      expect(find('.zammad-chat-agent-name')).toHaveTextContent('Anna Agent')
      expect(chat.el?.querySelectorAll('.zammad-chat-message--agent')).toHaveLength(1)
      expect(input()).toHaveAttribute('contenteditable', 'true')

      await vi.advanceTimersByTimeAsync(120_000)

      expect(modal()).toBeEmptyDOMElement()
      expect(server.runs('chatVisitorEnd')).toEqual([])
    })

    it('apologizes to a waiting visitor whose session ended meanwhile, once nobody said who closed it', async () => {
      await load()
      await open()

      server.handlers?.disconnected?.()
      server.sessionState = undefined

      await subscribe(true)

      expect(modal()).not.toHaveTextContent('We are sorry')
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBe('visitor-token')

      await vi.advanceTimersByTimeAsync(3_000)

      expect(modal()).toHaveTextContent('We are sorry')
      expect(window.sessionStorage.getItem(TOKEN_NAME)).toBeNull()
      expect(server.unsubscribe).toHaveBeenCalledOnce()
      expect(server.runs('chatVisitorEnd')).toEqual([])
    })
  })

  describe('on a phone', () => {
    let matchMedia: typeof window.matchMedia

    beforeEach(() => {
      // Not known to jsdom.
      Object.defineProperty(document, 'scrollingElement', {
        configurable: true,
        value: document.documentElement,
      })

      ;({ matchMedia } = window)
      window.matchMedia = vi.fn((query: string) => ({
        matches: query === '(max-width: 768px)',
      })) as unknown as typeof window.matchMedia
    })

    afterEach(() => {
      Reflect.deleteProperty(document, 'scrollingElement')

      window.matchMedia = matchMedia
    })

    it('keeps the page behind the open chat from scrolling, and gives it back as it was', async () => {
      const root = document.scrollingElement as HTMLElement

      await load()

      root.scrollTop = 150

      await open()

      expect(root).toHaveStyle({ overflow: 'hidden', position: 'fixed' })

      root.scrollTop = 0

      await closeWidget()

      expect(root).not.toHaveStyle({ overflow: 'hidden' })
      expect(root).not.toHaveStyle({ position: 'fixed' })
      expect(root.scrollTop).toBe(150)
    })

    it('leaves the page alone when the widget is closed before it finished opening', async () => {
      const root = document.scrollingElement as HTMLElement

      await load()

      root.scrollTop = 150

      find('.js-chat-open').click()
      find('.js-chat-toggle').click()
      chat.el?.dispatchEvent(new Event('transitionend'))

      await settle()

      expect(root).not.toHaveStyle({ position: 'fixed' })
      expect(root).not.toHaveStyle({ overflow: 'hidden' })
      expect(root.scrollTop).toBe(150)
    })

    it('gives the page back as well when the website removes the open widget', async () => {
      const root = document.scrollingElement as HTMLElement

      await load()
      await open()

      chat.destroy({ remove: true })

      expect(root).not.toHaveStyle({ position: 'fixed' })
    })

    it('leaves the keyboard closed when the agent accepts', async () => {
      await load()
      await open()

      accept()

      expect(document.activeElement).not.toBe(input())
    })
  })
})
