// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { zammadAddress } from './address.ts'
import {
  connectionLostMessage,
  fetchState,
  unavailableMessage,
  type Agent,
  type VisitorState,
} from './availability.ts'
import { GraphqlCable, GraphqlError } from './cable.ts'
import { Conversation } from './conversation.ts'
import { __, loadTranslations, resolveLanguage, translate, type Translations } from './i18n.ts'
import { convertImage, imageElement } from './image.ts'
import { Log } from './log.ts'
import { resolveOptions, type ZammadChatOptions } from './options.ts'
import { cleanPastedHtml, plainTextToHtml } from './paste.ts'
import { ChatSession, endSession, startSession } from './session.ts'
import {
  forgetChat,
  storedToken,
  storedUnsentMessage,
  storeToken,
  storeUnsentMessage,
} from './storage.ts'
import {
  agentTemplate,
  chatTemplate,
  escapeHtml,
  loaderTemplate,
  timeoutTemplate,
  waitingTemplate,
} from './templates.ts'
import { Timeout } from './timeout.ts'

interface Environment {
  // Where the script of the widget was loaded from.
  scriptAddress?: string
  // The languages a catalog exists for.
  locales: readonly string[]
  // Part of the names of the stylesheet and the catalogs of this build.
  digest: string
  reload?: () => void
}

type OnlineState = 'offline' | 'online' | 'connecting'

const ONLINE_STATE_LABELS: Record<OnlineState, string> = {
  offline: __('Offline'),
  online: __('Online'),
  connecting: __('Connecting'),
}

// The notices of the server that are meant for a visitor. Marked here, they are in the catalog of
// the widget.
const SERVER_NOTICES: ReadonlySet<string> = new Set([
  __('Conversation is transferred into another chat. Please stay tuned.'),
])

const FORMAT_COMMANDS: Record<string, string> = {
  b: 'bold',
  i: 'italic',
  u: 'underline',
  s: 'strikeThrough',
}

// A visitor who is accepted right away never gets to see a place on the waiting list.
const INITIAL_QUEUE_DELAY = 10_000

// How long a chat that turned out to be closed waits for the notice of who closed it.
const CLOSED_NOTICE_WAIT = 3_000

const FULLSCREEN = '(max-width: 768px)'

export class ZammadChat {
  readonly options: ZammadChatOptions

  el?: HTMLElement

  state: OnlineState | 'unsupported' = 'offline'

  isOpen = false

  private readonly log: Log

  private readonly idleTimeout: Timeout

  private readonly inactiveTimeout: Timeout

  private readonly waitingListTimeout: Timeout

  private readonly isFullscreen: boolean

  private translations: Translations = {}

  private readonly address: string

  private readonly cable: GraphqlCable

  private input?: HTMLElement

  private conversation?: Conversation

  private session?: ChatSession

  // Closed by the visitor, until Zammad answered: a page that unloads meanwhile still says so.
  private endingSession?: ChatSession

  private agent?: Agent

  // A chat that was asked for and has no token yet.
  private starting?: ReturnType<typeof startSession>

  // The end of the last chat on the server. What comes next waits for it: it travels on the
  // connection that would otherwise be closed under it.
  private ending: Promise<unknown> = Promise.resolve()

  // Counts what the widget set out to do. An answer of the server to something earlier is dropped.
  private run = 0

  private openRequested = false

  private inputDisabled = false

  private connectionLost = false

  // Runs while a chat that turned out to be closed waits for the notice of who closed it.
  private closedNoticeTimer?: ReturnType<typeof setTimeout>

  private queueDelay?: ReturnType<typeof setTimeout>

  private queueShown = false

  private queuePosition = 0

  private rootScrollOffset?: number

  constructor(
    options: Record<string, unknown> = {},
    private readonly environment: Environment = { locales: [], digest: '' },
  ) {
    this.options = resolveOptions(options)
    this.log = new Log(this.options.debug)
    this.address = zammadAddress(this.options.host, this.environment.scriptAddress) ?? ''
    // Connects with its first operation only, which a widget without an address never runs.
    this.cable = new GraphqlCable(this.address)
    this.isFullscreen = Boolean(window.matchMedia?.(FULLSCREEN).matches)

    this.idleTimeout = new Timeout(this.options.idleTimeout, () => {
      this.log.debug('idle timeout reached, hide widget')
      this.destroy({ remove: true })
    })
    this.inactiveTimeout = new Timeout(this.options.inactiveTimeout, () => {
      this.log.debug('inactive timeout reached, show timeout screen')
      this.showTimeout(this.inactiveReason())
    })
    this.waitingListTimeout = new Timeout(this.options.waitingListTimeout, () => {
      this.log.debug('waiting list timeout reached, show timeout screen')
      this.showTimeout(this.waitingListReason())
    })

    if (!this.supported()) {
      this.state = 'unsupported'
      return
    }

    this.button?.classList.add(this.options.inactiveClass)

    this.launch((current) => this.start(current))
  }

  T = (source: string, ...items: string[]) => translate(this.translations, source, ...items)

  open = () => {
    if (!this.el || this.isOpen) return

    // Zammad is being asked whether a chat can be started, the widget opens with the answer.
    this.openRequested = this.state !== 'online'

    if (this.openRequested) return

    this.isOpen = true
    this.show()

    const { el } = this

    el.classList.add('zammad-chat-is-open')

    // A chat that goes on after the page was loaded is there at once.
    if (this.session) {
      this.onOpenAnimationEnd()
      return
    }

    this.showLoader()

    el.style.transform = `translateY(${this.remainingHeight()}px)`
    // Measuring makes the browser apply the start position before the animation.
    el.getBoundingClientRect()
    el.addEventListener('transitionend', this.onOpenAnimationEnd)
    el.classList.add('zammad-chat--animate')
    el.getBoundingClientRect()
    el.style.transform = ''

    this.launch((current) => this.beginChat(current))

    if (!this.animates()) this.onOpenAnimationEnd()
  }

  close = (event?: Event) => {
    if (!this.el || !this.isOpen) return

    // The header opens the widget on a click, the toggle inside of it closes it.
    event?.stopPropagation()

    this.run += 1
    this.endChat()

    // Until Zammad answered again whether a chat can be started, see recheck.
    this.state = 'offline'

    this.enableScrollOnRoot()

    // An open animation that is cut short ends with no event of its own.
    this.el.removeEventListener('transitionend', this.onOpenAnimationEnd)
    this.el.addEventListener('transitionend', this.onCloseAnimationEnd)
    this.el.classList.add('zammad-chat--animate')
    this.el.style.transform = `translateY(${this.remainingHeight()}px)`

    if (!this.animates()) this.onCloseAnimationEnd()
  }

  toggle = (event?: Event) => {
    if (this.isOpen) {
      this.close(event)
    } else {
      this.open()
    }
  }

  show() {
    if (this.state !== 'online') return

    this.el?.classList.add('zammad-chat-is-loaded', 'zammad-chat-is-shown')
  }

  destroy({ remove = false } = {}) {
    this.log.debug('destroy widget', { remove })

    this.stop()

    if (!remove) return

    this.enableScrollOnRoot()

    this.el?.remove()
    this.el = undefined
    this.isOpen = false

    // The button can no longer open anything.
    this.button?.classList.add(this.options.inactiveClass)
    this.button?.style.setProperty('display', 'none')
    this.button?.removeEventListener('click', this.open)

    window.removeEventListener('hashchange', this.onHashChange)
    window.removeEventListener('pagehide', this.onPageHide)
    window.removeEventListener('pageshow', this.onPageShow)
  }

  private get button() {
    return document.querySelector<HTMLElement>(`.${this.options.buttonClass}`)
  }

  private get topicId() {
    return Number(this.options.chatId)
  }

  private supported() {
    if (!window.WebSocket) {
      this.log.error('browser not supported!')
      return false
    }

    if (!this.options.chatId) {
      this.log.error('need chatId as option!')
      return false
    }

    if (!this.address) {
      this.log.error('need the address of Zammad as host option!')
      return false
    }

    return true
  }

  private launch(task: (current: () => boolean) => Promise<void>) {
    this.run += 1

    const { run } = this
    const current = () => run === this.run

    task(current).catch((error: Error) => {
      if (!current()) return

      this.log.debug(error)
      this.onError(connectionLostMessage)
    })
  }

  // Ends what the widget is doing and leaves it as it is shown. Like the old widget it is not
  // over for good: closed by the visitor, it asks Zammad anew.
  private stop() {
    this.run += 1

    this.setOnlineState('offline')

    this.idleTimeout.stop()
    this.inactiveTimeout.stop()
    this.waitingListTimeout.stop()
    this.clearQueueDelay()
    this.clearClosedNoticeTimer()

    this.session?.stop()
    this.session = undefined

    this.ending = this.ending.then(() => this.cable.close())
  }

  private async start(current: () => boolean) {
    const { cable, address } = this
    const token = storedToken()

    const [state, translations] = await Promise.all([
      fetchState(cable, this.topicId, token),
      this.loadTranslations(address),
      this.loadCss(address),
    ])

    // The website gave the widget up while it was starting.
    if (!current()) return

    this.translations = translations

    if (token && (state.state === 'waiting' || state.state === 'running')) {
      this.render()

      // Connected first: a website that opens the widget in its onReady goes on with this chat.
      const session = this.connectSession(token)

      this.onReady()

      // The website gave the widget up once it was told that it is ready.
      if (!current()) return

      this.resumeChat(session, state)
      return
    }

    forgetChat()

    // Nothing is exchanged until the visitor opens the chat.
    cable.close()

    if (state.state !== 'online') {
      this.onError(unavailableMessage(state))
      return
    }

    this.render()
    this.onReady()
  }

  // The old widget connects anew whenever it was closed, and so learns whether a chat can still
  // be started.
  private async recheck(current: () => boolean) {
    await this.ending

    if (!current()) return

    const { cable } = this
    const state = await fetchState(cable, this.topicId)

    if (!current()) return

    cable.close()

    if (state.state !== 'online') {
      this.onError(unavailableMessage(state))
      return
    }

    this.onReady()

    if (this.openRequested) this.open()
  }

  private loadTranslations(address: string): Promise<Translations> {
    const { locales } = this.environment
    const language = resolveLanguage(this.options.lang, locales)

    this.options.lang = language

    if (!language || !locales.includes(language)) return Promise.resolve({})

    return loadTranslations(language, this.builtFile(address, `locales/${language}`, 'js'))
  }

  // Web servers keep the files of a build for good, their names change with their content.
  private builtFile(address: string, name: string, extension: string) {
    return `${address}/assets/chat/widget/${name}-${this.environment.digest}.${extension}`
  }

  private loadCss(address: string) {
    if (!this.options.cssAutoload) return Promise.resolve()

    const url = this.options.cssUrl || this.builtFile(address, 'chat', 'css')

    this.log.debug(`load css from '${url}'`)

    return new Promise<void>((resolve, reject) => {
      const link = document.createElement('link')

      link.rel = 'stylesheet'
      link.href = url
      link.onload = () => {
        resolve()
        // Last, a hook of the website that fails must not keep the widget from starting.
        this.options.onCssLoaded?.()
      }
      // Without its stylesheet the widget would cover the page as plain text.
      link.onerror = () => reject(new Error(`the stylesheet could not be loaded from '${url}'`))

      document.head.appendChild(link)
    })
  }

  private render() {
    const template = document.createElement('template')

    template.innerHTML = chatTemplate(this.options, {
      title: this.T(this.options.title),
      scrollHint: this.T(this.options.scrollHint),
      placeholder: this.T(__('Compose your message…')),
      send: this.T(__('Send')),
    }).trim()

    const el = template.content.firstElementChild as HTMLElement
    const input = el.querySelector('.zammad-chat-input') as HTMLElement

    this.el = el
    this.input = input
    this.conversation = new Conversation(
      el.querySelector('.zammad-chat-body') as HTMLElement,
      el.querySelector('.zammad-scroll-hint') as HTMLElement,
      this.options,
      () => this.T(__('Today')),
    )

    this.options.target.appendChild(el)

    el.querySelector('.js-chat-open')?.addEventListener('click', this.open)
    el.querySelector('.js-chat-toggle')?.addEventListener('click', this.toggle)
    el.querySelector('.js-chat-status')?.addEventListener('click', (event) =>
      event.stopPropagation(),
    )
    el.querySelector('.zammad-chat-controls')?.addEventListener('submit', (event) => {
      // Otherwise the browser would send the form, and with it leave the page of the website.
      event.preventDefault()
      this.sendMessage()
    })

    input.addEventListener('keydown', this.onKeydown)
    input.addEventListener('input', this.onInput)
    input.addEventListener('paste', this.onPaste)
    input.addEventListener('drop', this.onDrop)

    window.addEventListener('hashchange', this.onHashChange)
    window.addEventListener('pagehide', this.onPageHide)
    window.addEventListener('pageshow', this.onPageShow)

    this.idleTimeout.start()
  }

  private onReady() {
    this.setOnlineState('online')

    this.log.debug('widget ready for use')

    this.button?.addEventListener('click', this.open)
    this.button?.classList.remove(this.options.inactiveClass)

    this.options.onReady?.()

    if (this.options.show) this.show()
  }

  private onError(message: string) {
    this.log.debug(message)

    this.button?.classList.add('zammad-chat-is-hidden')

    if (this.isOpen) {
      this.setModal('')
      this.conversation?.addStatus(escapeHtml(message))
      this.disableInput()
      this.stop()
    } else {
      this.destroy({ remove: true })
    }

    this.options.onError?.(message)
  }

  private async beginChat(current: () => boolean) {
    await this.ending

    if (!current()) return

    const starting = startSession(this.cable, this.topicId, window.location.href)

    this.starting = starting

    const started = await starting.catch(async (error: unknown) => {
      if (!(error instanceof GraphqlError && error.type === 'Exceptions::Forbidden')) throw error

      await this.refuseChat(current)
    })

    if (!started || !current()) return

    const { sessionToken, position } = started

    this.starting = undefined

    storeToken(sessionToken)

    this.connectSession(sessionToken)
    this.onPosition(position)
  }

  // Zammad no longer offers a chat to the visitor, e.g. since the last agent went offline after the
  // widget was loaded. It tells why as on a load.
  private async refuseChat(current: () => boolean) {
    const state = await fetchState(this.cable, this.topicId)

    if (!current()) return

    this.starting = undefined
    this.onError(unavailableMessage(state))
  }

  private resumeChat(session: ChatSession, state: VisitorState) {
    session.pageChanged(window.location.href)

    // Also for a chat an agent transferred, which waits with its conversation: it goes on as on a
    // page that was not left.
    if (state.agent) {
      this.onAccepted(state.agent)
      this.conversation?.showHistory(state.messages ?? [])
    } else {
      this.showQueue(state.position ?? 0)
    }

    this.open()
    this.conversation?.scrollToBottom()

    const unsent = storedUnsentMessage()

    if (unsent && this.agent && this.input) {
      this.input.innerHTML = unsent
      this.input.focus()
    }
  }

  private connectSession(token: string) {
    const session = new ChatSession(this.cable, this.topicId, token, {
      position: (position) => this.onPosition(position),
      accepted: (agent) => (this.agent ? this.replaceAgent(agent) : this.onAccepted(agent)),
      message: ({ content }) => this.onAgentMessage(content),
      typing: () => this.onAgentTyping(),
      notice: (text) => this.onNotice(text),
      closed: (name) => this.onSessionClosed(name),
      state: (state, reconnected) => this.onSessionState(state, reconnected),
      gone: () => this.onSessionGone(),
      connectionLost: () => this.onConnectionLost(),
      error: (error) => this.log.debug(error),
    })

    this.session = session
    this.connectionLost = false

    session.connect()

    return session
  }

  // The chat ends for the agent as well.
  private endChat() {
    const { cable, session, starting } = this
    // The server has closed it already, and would refuse the end.
    const closed = Boolean(this.closedNoticeTimer)

    this.inactiveTimeout.stop()
    this.waitingListTimeout.stop()
    this.clearQueueDelay()
    this.clearClosedNoticeTimer()

    forgetChat()

    this.session = undefined
    this.starting = undefined

    if (session && closed) {
      session.stop()
    } else if (session) {
      this.endingSession = session
      this.ending = session.end().finally(() => {
        if (this.endingSession === session) this.endingSession = undefined
      })
    } else if (starting) {
      // It can only be closed once it has a token.
      this.ending = starting.then(
        ({ sessionToken }) => endSession(cable, sessionToken),
        () => undefined,
      )
    }
  }

  // Like the old widget, a visitor who moves up the waiting list waits the whole time again.
  private onPosition(position: number, { moved = true } = {}) {
    this.queuePosition = position

    if (this.agent || this.closedNoticeTimer) return

    if (this.queueShown) {
      this.showQueue(position)
      if (moved) this.waitingListTimeout.start()
      return
    }

    this.queueDelay ??= setTimeout(() => this.showQueue(this.queuePosition), INITIAL_QUEUE_DELAY)
  }

  private showQueue(position: number) {
    this.clearQueueDelay()

    this.setModal(
      waitingTemplate({
        busy: this.T(__('All colleagues are busy.')),
        position: this.T(
          __('You are on waiting list position <strong>%s</strong>.'),
          String(position),
        ),
      }),
    )

    if (this.queueShown) return

    this.queueShown = true
    this.waitingListTimeout.start()
  }

  private clearClosedNoticeTimer() {
    clearTimeout(this.closedNoticeTimer)
    this.closedNoticeTimer = undefined
  }

  private clearQueueDelay() {
    clearTimeout(this.queueDelay)
    this.queueDelay = undefined
  }

  private onAccepted(agent: Agent) {
    // An accept that arrives after the end of the waiting chat would let the visitor write to nobody.
    if (!this.el || !this.session || this.closedNoticeTimer) return

    this.clearQueueDelay()

    this.conversation?.clear()

    this.showAgent(agent)

    this.enableInput()
    this.setModal('')

    this.showAgentHeader(true)

    // On a phone the keyboard would cover the chat that just began.
    if (!this.isFullscreen) this.input?.focus()

    this.setOnlineState('online')

    this.waitingListTimeout.stop()
    this.idleTimeout.stop()
    this.inactiveTimeout.start()

    this.options.onConnectionEstablished?.({ agent, session_id: this.session.token })
  }

  // The next agent accepted a chat that an agent transferred. The conversation goes on, and the
  // website's onConnectionEstablished stays one call per chat, as in the old widget.
  private replaceAgent(agent: Agent) {
    if (agent.name === this.agent?.name && agent.avatar === this.agent.avatar) return

    this.showAgent(agent)
  }

  private showAgent(agent: Agent) {
    this.agent = agent

    const header = this.el?.querySelector('.zammad-chat-agent')

    if (header) header.innerHTML = agentTemplate(agent)
  }

  private onAgentMessage(content: string) {
    if (!this.agent) {
      this.session?.catchUp()
      return
    }

    if (!this.closedNoticeTimer) this.inactiveTimeout.start()
    this.conversation?.addAgentMessage(content)
  }

  private onAgentTyping() {
    if (this.agent) {
      this.conversation?.showTyping()
    } else {
      this.session?.catchUp()
    }
  }

  private onNotice(text: string) {
    if (!SERVER_NOTICES.has(text)) return

    this.conversation?.addStatus(escapeHtml(this.T(text)))
  }

  private onSessionState(state: VisitorState, reconnected: boolean) {
    // A chat the agent transferred waits as well, and the next agent's accept starts nothing anew
    // that would let the visitor write again. Transferred before anything was said, its state
    // holds no conversation.
    if (state.state === 'waiting' && this.agent && !state.agent) {
      this.onReconnected(reconnected)
      return
    }

    if (state.state === 'waiting' && !state.agent) {
      this.onPosition(state.position ?? this.queuePosition, { moved: false })
      return
    }

    // A waiting chat with an agent was accepted and transferred while nothing was heard.
    if ((state.state !== 'running' && state.state !== 'waiting') || !state.agent) {
      this.onSessionGone()
      return
    }

    if (this.agent) this.replaceAgent(state.agent)
    else this.onAccepted(state.agent)

    // Sent while the state was asked: the answer lacks them, and their own update is not shown.
    this.conversation?.catchUp(state.messages ?? [], this.session?.unanswered)

    this.onReconnected(reconnected)
  }

  private onReconnected(reconnected: boolean) {
    if (!reconnected || !this.connectionLost || this.closedNoticeTimer) return

    this.connectionLost = false

    this.enableInput()
    this.setOnlineState('online')
    this.conversation?.addStatus(this.T(__('Connection re-established')))

    this.options.onConnectionReestablished?.()
  }

  private onConnectionLost() {
    if (!this.agent || this.connectionLost || this.closedNoticeTimer) return

    this.connectionLost = true

    this.disableInput()
    this.setOnlineState('connecting')
    this.conversation?.hideTyping()
    this.conversation?.addStatus(this.T(__('Connection lost')))
  }

  private onSessionClosed(name: string) {
    if (!this.session) return

    const { token } = this.session

    if (this.agent) {
      this.conversation?.hideTyping()
      this.conversation?.addStatus(this.T(__('Chat closed by %s'), escapeHtml(name)))
      this.finishChat()
    } else {
      // The waiting list covers the conversation. The old widget kept waiting, and so apologized
      // once the waiting list time was over.
      this.finishChat()
      this.showRestart(this.waitingListReason())
    }

    this.options.onSessionClosed?.({ session_id: token, realname: name })
  }

  // The session ended and nobody said so, e.g. while the connection was lost.
  private onSessionGone() {
    if (!this.session || this.closedNoticeTimer) return

    // The server closes the session before it tells who closed it: an answer in between tells of
    // the end first. The notice still follows, unless it was sent while nothing listened.
    this.inactiveTimeout.stop()
    this.idleTimeout.stop()
    this.waitingListTimeout.stop()
    this.clearQueueDelay()
    this.disableInput()
    this.setOnlineState('offline')

    this.closedNoticeTimer = setTimeout(() => {
      if (this.agent) this.finishChat()
      else this.showTimeout(this.waitingListReason())
    }, CLOSED_NOTICE_WAIT)
  }

  // The chat is over and stays to be read.
  private finishChat() {
    forgetChat()

    this.disableInput()
    this.stop()
  }

  private showTimeout(reason: string) {
    this.showRestart(reason)
    this.endChat()
    this.stop()
  }

  private showRestart(reason: string) {
    this.setModal(
      timeoutTemplate(this.options, {
        reason,
        restart: this.T(__('Start new conversation')),
      }),
    )

    this.el
      ?.querySelector('.js-restart')
      ?.addEventListener('click', () => this.environment.reload?.())
  }

  private inactiveReason() {
    const minutes = String(this.options.inactiveTimeout)

    if (!this.agent) {
      return this.T(
        __("Since you didn't respond in the last %s minutes your conversation was closed."),
        minutes,
      )
    }

    return this.T(
      __(
        "Since you didn't respond in the last %s minutes your conversation with <strong>%s</strong> was closed.",
      ),
      minutes,
      escapeHtml(this.agent.name),
    )
  }

  private waitingListReason() {
    return this.T(
      __(
        'We are sorry, it is taking longer than expected to get a slot. Please try again later or send us an email. Thank you!',
      ),
    )
  }

  private sendMessage() {
    const { input, session } = this

    if (!input || !session || !this.agent || this.inputDisabled) return
    if (!input.textContent?.trim() && !input.querySelector('img')) return

    const content = input.innerHTML

    this.inactiveTimeout.start()

    storeUnsentMessage(undefined)

    this.conversation?.addOwnMessage(content)

    input.innerHTML = ''

    session.sendMessage(content)
  }

  private onKeydown = (event: KeyboardEvent) => {
    // Enter also confirms a word of an input method, which is not the end of the message. Safari
    //   ends the composition before that key, which only its key code 229 still tells apart.
    const confirmsInputMethod = event.isComposing || event.keyCode === 229

    if (event.key === 'Enter' && !event.shiftKey && !confirmsInputMethod) {
      event.preventDefault()
      this.sendMessage()
      return
    }

    const command = FORMAT_COMMANDS[event.key.toLowerCase()]

    if (!command || event.altKey || event.ctrlKey === event.metaKey) return

    event.preventDefault()
    document.execCommand?.(command)
  }

  private onInput = () => {
    if (!this.session || !this.agent) return

    this.conversation?.markRead()

    storeUnsentMessage(this.input?.innerHTML)

    this.session.typing()
    this.inactiveTimeout.start()
  }

  private get writable() {
    return Boolean(this.input && this.session && this.agent && !this.inputDisabled)
  }

  private onPaste = (event: ClipboardEvent) => {
    event.preventDefault()

    const data = event.clipboardData

    if (!data || !this.writable) return

    const html = cleanPastedHtml(data.getData('text/html'))
    const text = data.getData('text/plain')
    const hasText = Boolean(html.replace(/<[^>]*>|&nbsp;/g, '').trim() || text.trim())

    // Office puts a picture of what was copied next to its text, which is what the visitor means.
    if (!hasText) {
      const image = [...data.items]
        .find((item) => item.kind === 'file' && item.type.startsWith('image/'))
        ?.getAsFile()

      if (image) this.insertImage(image)

      return
    }

    if (html) {
      this.insertHtml(html)
      return
    }

    // A single line joins the line it is pasted into.
    if (
      !/[\r\n]/.test(text) &&
      document.activeElement === this.input &&
      document.execCommand?.('insertText', false, text)
    ) {
      return
    }

    this.insertHtml(plainTextToHtml(text))
  }

  // Only a file counts: dropped text or links would bring markup the input does not clean.
  private onDrop = (event: DragEvent) => {
    event.preventDefault()

    const file = event.dataTransfer?.files[0]

    if (!file?.type.startsWith('image/') || !this.writable) return

    const position = this.caretRangeAt(event.clientX, event.clientY)

    this.insertImage(file, position)
  }

  private insertHtml(html: string) {
    const { input } = this

    if (!input) return

    // Inserting at the caret of another element of the website would hand it the content.
    if (document.activeElement === input && document.execCommand?.('insertHTML', false, html)) {
      return
    }

    input.insertAdjacentHTML('beforeend', html)
    this.onInput()
  }

  private insertImage(file: File, position?: Range) {
    const { session } = this

    convertImage(file).then(
      ({ dataUrl, width }) => {
        // The conversion can outlast the chat the image was meant for.
        if (!this.writable || this.session !== session) return

        const image = imageElement(dataUrl, width, window.devicePixelRatio > 1)

        if (!position) {
          this.insertHtml(image.outerHTML)
          return
        }

        position.insertNode(image)
        this.onInput()
      },
      (error: Error) => this.log.debug(error),
    )
  }

  private caretRangeAt(x: number, y: number) {
    const { input } = this

    if (document.caretPositionFromPoint) {
      const position = document.caretPositionFromPoint(x, y)

      if (!position || !input?.contains(position.offsetNode)) return undefined

      const range = document.createRange()

      range.setStart(position.offsetNode, position.offset)
      range.collapse(true)

      return range
    }

    const range = document.caretRangeFromPoint?.(x, y)

    return range && input?.contains(range.startContainer) ? range : undefined
  }

  private onHashChange = () => {
    if (this.isOpen) {
      this.session?.hashChanged(window.location.href)
      return
    }

    // A visitor who moves on within a single page application is still around.
    this.idleTimeout.start()
  }

  private onPageHide = () => (this.session ?? this.endingSession)?.leave()

  // The page was not loaded but taken out of the cache of the browser, with its chat.
  private onPageShow = (event: PageTransitionEvent) => {
    if (event.persisted) this.session?.heartbeat()
  }

  private onOpenAnimationEnd = () => {
    if (!this.el) return

    this.el.removeEventListener('transitionend', this.onOpenAnimationEnd)
    this.el.classList.remove('zammad-chat--animate')
    this.el.classList.add('zammad-chat-is-shown')

    this.idleTimeout.stop()

    if (this.isFullscreen) this.disableScrollOnRoot()

    this.options.onOpenAnimationEnd?.()
  }

  private onCloseAnimationEnd = () => {
    if (!this.el) return

    this.el.removeEventListener('transitionend', this.onCloseAnimationEnd)
    this.el.classList.remove('zammad-chat-is-open', 'zammad-chat--animate')
    this.el.style.transform = ''

    this.showLoader()

    this.showAgentHeader(false)

    // Opened by the button of the website only, it has no bar to go back to.
    if (!this.options.show) {
      this.el.classList.remove('zammad-chat-is-shown', 'zammad-chat-is-loaded')
    }

    this.isOpen = false
    this.agent = undefined
    this.queueShown = false
    this.connectionLost = false

    this.conversation?.clear()

    if (this.input) this.input.innerHTML = ''

    this.idleTimeout.start()

    this.launch((current) => this.recheck(current))

    // Last, the website may give the widget up in it.
    this.options.onCloseAnimationEnd?.()
  }

  private showAgentHeader(shown: boolean) {
    const hidden = 'zammad-chat-is-hidden'

    this.el?.querySelector('.zammad-chat-welcome')?.classList.toggle(hidden, shown)
    this.el?.querySelector('.zammad-chat-agent')?.classList.toggle(hidden, !shown)
    this.el?.querySelector('.zammad-chat-agent-status')?.classList.toggle(hidden, !shown)
  }

  private setOnlineState(state: OnlineState) {
    this.state = state

    const badge = this.el?.querySelector<HTMLElement>('.zammad-chat-agent-status')

    if (!badge) return

    badge.dataset.status = state
    badge.textContent = this.T(ONLINE_STATE_LABELS[state])
  }

  private disableInput() {
    this.inputDisabled = true
    this.input?.setAttribute('contenteditable', 'false')
    this.el?.querySelector('.zammad-chat-send')?.setAttribute('disabled', '')
  }

  private enableInput() {
    this.inputDisabled = false
    this.input?.setAttribute('contenteditable', 'true')
    this.el?.querySelector('.zammad-chat-send')?.removeAttribute('disabled')
  }

  private setModal(html: string) {
    const modal = this.el?.querySelector('.zammad-chat-modal')

    if (modal) modal.innerHTML = html
  }

  private showLoader() {
    this.setModal(loaderTemplate({ connecting: this.T(__('Connecting')) }))
  }

  // On a phone the open chat fills the screen, and the page behind it must not scroll along.
  private disableScrollOnRoot() {
    const root = document.scrollingElement as HTMLElement | null

    if (!root) return

    this.rootScrollOffset = root.scrollTop
    root.style.overflow = 'hidden'
    root.style.position = 'fixed'
  }

  private enableScrollOnRoot() {
    const root = document.scrollingElement as HTMLElement | null

    if (!root || this.rootScrollOffset === undefined) return

    root.style.overflow = ''
    root.style.position = ''
    root.scrollTop = this.rootScrollOffset

    this.rootScrollOffset = undefined
  }

  // The CSS of a website can switch the animation off, and no event tells its end then.
  private animates() {
    if (!this.el) return false

    const { transitionProperty, transitionDuration } = getComputedStyle(this.el)

    return (
      transitionProperty !== 'none' &&
      transitionDuration.split(',').some((duration) => parseFloat(duration) !== 0)
    )
  }

  // What of the open widget lies below its header, i.e. how far it slides.
  private remainingHeight() {
    const header = this.el?.querySelector<HTMLElement>('.zammad-chat-header')

    return (this.el?.clientHeight ?? 0) - (header?.offsetHeight ?? 0)
  }
}
