// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/* eslint-disable no-restricted-syntax -- the widget tells its stylesheet and the website what it shows by class names, and jsdom loads no stylesheet */

import { GraphqlCable } from '../cable.ts'
import { ZammadChat } from '../ZammadChat.ts'

import { fakeServer } from './support/server.ts'

import type { VisitorState } from '../availability.ts'

vi.mock('../cable.ts')

const environment = {
  scriptAddress: 'https://zammad.example.com/chat/widget.js',
  locales: ['de'],
  digest: '03680b43',
}

// Nothing in here loads a stylesheet or a catalog, their load events are fired by hand.
const settle = () => new Promise((resolve) => setTimeout(resolve))

const startChat = async (options: Record<string, unknown> = {}) => {
  const chat = new ZammadChat({ chatId: 1, cssAutoload: false, ...options }, environment)

  await settle()

  return chat
}

describe('ZammadChat', () => {
  let button: HTMLButtonElement
  let server: ReturnType<typeof fakeServer>

  beforeEach(() => {
    button = document.createElement('button')
    button.className = 'open-zammad-chat'
    document.body.appendChild(button)

    server = fakeServer()
  })

  afterEach(() => {
    document.body.innerHTML = ''
    document.head.innerHTML = ''
    document.documentElement.removeAttribute('lang')
    window.sessionStorage.clear()
    delete window.ZammadChatTranslations
    vi.clearAllMocks()
    vi.useRealTimers()
  })

  describe('while a chat can be started', () => {
    it('asks Zammad at the address of the script, for the topic given', async () => {
      await startChat({ chatId: '7' })

      expect(GraphqlCable).toHaveBeenCalledWith('https://zammad.example.com')
      expect(GraphqlCable.prototype.execute).toHaveBeenCalledWith(
        expect.stringContaining('chatVisitorState'),
        { topicId: 7 },
      )
    })

    it('shows the collapsed widget in the target and reports that it is ready', async () => {
      const onReady = vi.fn()
      const target = document.createElement('div')
      document.body.appendChild(target)

      const chat = await startChat({ target, onReady })

      expect(chat.el?.parentElement).toBe(target)
      expect(chat.el).toHaveClass('zammad-chat', 'zammad-chat-is-loaded', 'zammad-chat-is-shown')
      expect(chat.el).not.toHaveClass('zammad-chat-is-open')
      expect(onReady).toHaveBeenCalledOnce()
    })

    it('closes the connection until the visitor opens the chat', async () => {
      await startChat()

      expect(GraphqlCable.prototype.close).toHaveBeenCalled()
    })

    it('activates the button of the website', async () => {
      const chat = new ZammadChat({ chatId: 1, cssAutoload: false }, environment)

      expect(button).toHaveClass('is-inactive')

      await settle()

      expect(button).not.toHaveClass('is-inactive')

      button.click()

      expect(chat.isOpen).toBe(true)
    })

    it('keeps the widget hidden until the button is used, when it is not to be shown', async () => {
      const chat = await startChat({ show: false })

      expect(chat.el).not.toHaveClass('zammad-chat-is-shown')

      button.click()

      expect(chat.el).toHaveClass('zammad-chat-is-shown', 'zammad-chat-is-open')
    })

    it('opens on a click on its header and closes on a click on the toggle', async () => {
      const onOpenAnimationEnd = vi.fn()
      const onCloseAnimationEnd = vi.fn()
      const chat = await startChat({ onOpenAnimationEnd, onCloseAnimationEnd })

      chat.el?.querySelector<HTMLElement>('.js-chat-open')?.click()

      expect(chat.el).toHaveClass('zammad-chat-is-open')
      expect(chat.el?.querySelector('.zammad-chat-modal-text')).toHaveTextContent('Connecting')

      chat.el?.dispatchEvent(new Event('transitionend'))

      expect(onOpenAnimationEnd).toHaveBeenCalledOnce()

      chat.el?.querySelector<HTMLElement>('.js-chat-toggle')?.click()
      chat.el?.dispatchEvent(new Event('transitionend'))

      expect(chat.isOpen).toBe(false)
      expect(chat.el).not.toHaveClass('zammad-chat-is-open')
      expect(chat.el).toHaveClass('zammad-chat-is-shown')
      expect(onCloseAnimationEnd).toHaveBeenCalledOnce()
    })

    it('hides a widget again that only the button shows, when it is closed', async () => {
      const chat = await startChat({ show: false })

      button.click()
      chat.el?.dispatchEvent(new Event('transitionend'))
      chat.close()
      chat.el?.dispatchEvent(new Event('transitionend'))

      expect(chat.el).not.toHaveClass('zammad-chat-is-shown')
    })

    it('removes itself when it stays closed for the idle time after it was used', async () => {
      vi.useFakeTimers()

      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, idleTimeout: 2 }, environment)

      await vi.advanceTimersByTimeAsync(1_000)

      chat.open()
      chat.el?.dispatchEvent(new Event('transitionend'))
      chat.close()
      chat.el?.dispatchEvent(new Event('transitionend'))

      await vi.advanceTimersByTimeAsync(121_000)

      expect(document.querySelector('.zammad-chat')).toBeNull()
    })

    it('keeps the page of the website when its form is sent', async () => {
      const chat = await startChat()
      const submit = new Event('submit', { cancelable: true })

      chat.el?.querySelector('.zammad-chat-controls')?.dispatchEvent(submit)

      expect(submit.defaultPrevented).toBe(true)
    })

    it('has the look the designer of Channels > Chat writes into the snippet', async () => {
      const chat = await startChat({
        flat: true,
        fontSize: '12px',
        background: '#494d52',
        title: '<strong>Talk</strong> to us',
      })

      expect(chat.el).toHaveClass('zammad-chat--flat')
      expect(chat.el).toHaveStyle({ fontSize: '12px' })
      expect(chat.el?.querySelector('.zammad-chat-header')).toHaveStyle({ background: '#494d52' })
      expect(chat.el?.querySelector('.zammad-chat-send')).toHaveStyle({ background: '#494d52' })
      expect(chat.el?.querySelector('.zammad-chat-welcome-text')?.innerHTML).toBe(
        '<strong>Talk</strong> to us',
      )
    })

    it('removes itself when it was not opened for the idle time', async () => {
      vi.useFakeTimers()

      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, idleTimeout: 2 }, environment)

      await vi.advanceTimersByTimeAsync(119_000)

      expect(document.querySelector('.zammad-chat')).not.toBeNull()

      await vi.advanceTimersByTimeAsync(2_000)

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(chat.el).toBeUndefined()
      expect(button).toHaveClass('is-inactive')
      expect(button).toHaveStyle({ display: 'none' })
    })

    it('stays once it was opened', async () => {
      vi.useFakeTimers()

      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, idleTimeout: 2 }, environment)

      await vi.advanceTimersByTimeAsync(1_000)

      chat.open()
      chat.el?.dispatchEvent(new Event('transitionend'))

      await vi.advanceTimersByTimeAsync(300_000)

      expect(document.querySelector('.zammad-chat')).not.toBeNull()
    })
  })

  describe('while no chat can be started', () => {
    it.each<[VisitorState, string]>([
      [{ state: 'offline' }, 'Zammad Chat: No agent online'],
      [{ state: 'disabled' }, 'Zammad Chat: Chat is disabled'],
      [
        { state: 'queue_full', queueSize: 5 },
        'Zammad Chat: Too many clients in queue. Clients in queue: 5',
      ],
      [{ state: 'unavailable' }, 'Zammad Chat: Chat is not available'],
    ])('shows nothing and reports why for %o', async (state, message) => {
      server.state = state

      const onError = vi.fn()
      const onReady = vi.fn()

      await startChat({ onError, onReady })

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(button).toHaveClass('is-inactive', 'zammad-chat-is-hidden')
      expect(button).toHaveStyle({ display: 'none' })
      expect(onError).toHaveBeenCalledWith(message)
      expect(onReady).not.toHaveBeenCalled()
    })

    it('shows nothing when Zammad does not answer', async () => {
      vi.mocked(GraphqlCable.prototype.execute).mockRejectedValue(new Error('No answer'))

      const onError = vi.fn()

      await startChat({ onError })

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(onError).toHaveBeenCalledWith('Connection lost...')
    })
  })

  describe('when the website destroys it while it starts', () => {
    it('shows nothing and calls nothing, once the answer is there', async () => {
      const onReady = vi.fn()
      const onError = vi.fn()
      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, onReady, onError }, environment)

      chat.destroy({ remove: true })

      await settle()

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(chat.state).toBe('offline')
      expect(button).toHaveClass('is-inactive')
      expect(onReady).not.toHaveBeenCalled()
      expect(onError).not.toHaveBeenCalled()
    })

    it('reports no error for the answer it no longer waits for', async () => {
      vi.mocked(GraphqlCable.prototype.execute).mockRejectedValue(
        new Error('the connection was closed'),
      )

      const onError = vi.fn()
      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, onError }, environment)

      chat.destroy()

      await settle()

      expect(onError).not.toHaveBeenCalled()
    })
  })

  describe('without what it needs', () => {
    it('does nothing without a topic, and leaves the button alone', async () => {
      const chat = new ZammadChat({ cssAutoload: false }, environment)

      await settle()

      expect(chat.state).toBe('unsupported')
      expect(GraphqlCable.prototype.execute).not.toHaveBeenCalled()
      expect(button).not.toHaveClass('is-inactive')
    })

    it('does nothing when it cannot tell where Zammad is', async () => {
      const chat = new ZammadChat({ chatId: 1 }, { locales: [], digest: '' })

      await settle()

      expect(chat.state).toBe('unsupported')
      expect(GraphqlCable.prototype.execute).not.toHaveBeenCalled()
    })
  })

  describe('stylesheet', () => {
    const stylesheet = () => document.head.querySelector<HTMLLinkElement>('link[rel=stylesheet]')

    it('loads the stylesheet of its build from Zammad and waits for it', async () => {
      const onCssLoaded = vi.fn()
      const onReady = vi.fn()

      new ZammadChat({ chatId: 1, onCssLoaded, onReady }, environment)

      await settle()

      expect(stylesheet()?.href).toBe(
        'https://zammad.example.com/assets/chat/widget/chat-03680b43.css',
      )
      expect(onReady).not.toHaveBeenCalled()

      stylesheet()?.onload?.(new Event('load'))

      await settle()

      expect(onCssLoaded).toHaveBeenCalledOnce()
      expect(onReady).toHaveBeenCalledOnce()
    })

    it('starts all the same when the website fails in its onCssLoaded', async () => {
      const onReady = vi.fn()
      const onCssLoaded = () => {
        throw new Error('of the website')
      }

      new ZammadChat({ chatId: 1, onCssLoaded, onReady }, environment)

      await settle()

      expect(() => stylesheet()?.onload?.(new Event('load'))).toThrow('of the website')

      await settle()

      expect(onReady).toHaveBeenCalledOnce()
    })

    it('loads the stylesheet of the website instead, when one is given', async () => {
      new ZammadChat({ chatId: 1, cssUrl: 'https://website.example.com/chat.css' }, environment)

      await settle()

      expect(stylesheet()?.href).toBe('https://website.example.com/chat.css')
    })

    it('loads none when the website brings its own', async () => {
      await startChat({ cssAutoload: false })

      expect(stylesheet()).toBeNull()
    })

    it('shows nothing when the stylesheet cannot be loaded', async () => {
      const onError = vi.fn()

      new ZammadChat({ chatId: 1, onError }, environment)

      await settle()

      stylesheet()?.onerror?.(new Event('error'))

      await settle()

      expect(document.querySelector('.zammad-chat')).toBeNull()
      expect(onError).toHaveBeenCalledWith('Connection lost...')
    })
  })

  describe('language', () => {
    const catalogScript = () =>
      document.head.querySelector<HTMLScriptElement>('script[src*="/assets/chat/widget/locales/"]')

    const loadCatalog = async () => {
      window.ZammadChatTranslations = {
        de: {
          '<strong>Chat</strong> with us!': '<strong>Chatte</strong> mit uns!',
          Send: 'Senden',
        },
      }

      await settle()

      catalogScript()?.onload?.(new Event('load'))

      await settle()
    }

    it('asks Zammad for the catalog of its build', async () => {
      document.documentElement.setAttribute('lang', 'de')

      await startChat()

      expect(catalogScript()?.src).toBe(
        'https://zammad.example.com/assets/chat/widget/locales/de-03680b43.js',
      )
    })

    it('speaks the language of the page', async () => {
      document.documentElement.setAttribute('lang', 'de-de')

      const chat = new ZammadChat({ chatId: 1, cssAutoload: false }, environment)

      await loadCatalog()

      expect(chat.options.lang).toBe('de')
      expect(chat.el?.querySelector('.zammad-chat-welcome-text')?.innerHTML).toBe(
        '<strong>Chatte</strong> mit uns!',
      )
      expect(chat.el?.querySelector('.zammad-chat-send')).toHaveTextContent('Senden')
    })

    it('speaks the language given over the one of the page', async () => {
      document.documentElement.setAttribute('lang', 'fr')

      const chat = new ZammadChat({ chatId: 1, cssAutoload: false, lang: 'de' }, environment)

      await loadCatalog()

      expect(chat.el?.querySelector('.zammad-chat-send')).toHaveTextContent('Senden')
    })

    it('stays English, without asking for a catalog, for a language that has none', async () => {
      document.documentElement.setAttribute('lang', 'fi')

      const chat = await startChat()

      expect(catalogScript()).toBeNull()
      expect(chat.el?.querySelector('.zammad-chat-send')).toHaveTextContent('Send')
    })
  })
})
