// Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

import { fetchState, type Agent, type Message, type VisitorState } from './availability.ts'
import { GraphqlError, type CableSubscription, type GraphqlCable } from './cable.ts'

interface SessionUpdate {
  position?: number | null
  agent?: Agent | null
  message?: Message | null
  typing?: boolean | null
  leftBy?: string | null
  closedBy?: string | null
  notice?: string | null
  heartbeatRequested?: boolean | null
}

export interface SessionHandlers {
  position: (position: number) => void
  accepted: (agent: Agent) => void
  message: (message: Message) => void
  typing: () => void
  // In English, as the server sends it.
  notice: (text: string) => void
  closed: (name: string) => void
  // What the server knows of the session, asked after every subscription: the answer to what
  // happened while nothing was subscribed.
  state: (state: VisitorState, reconnected: boolean) => void
  // The session is no longer open, and nobody said who closed it.
  gone: () => void
  connectionLost: () => void
  error: (error: Error) => void
}

// Well inside the window the server counts a beat for: a background tab may fire its timers a
// minute late.
const HEARTBEAT_INTERVAL = 30_000
const TYPING_INTERVAL = 1_500
// The server confirms a subscription before its stream listens, what is sent meanwhile is lost.
// Asked for later, the state holds it.
const STREAM_READY_DELAY = 1_000
// A server that fails to answer is not helped by being asked more often.
const STATE_RETRY_DELAY = 5_000

const sessionOperation = (name: string) => `
  mutation ${name}($sessionToken: String!) {
    ${name}(sessionToken: $sessionToken) {
      success
    }
  }
`

const START = `
  mutation chatVisitorStart($topicId: Int!, $url: String) {
    chatVisitorStart(topicId: $topicId, url: $url) {
      sessionToken
      position
    }
  }
`

const MESSAGE_ADD = `
  mutation chatVisitorMessageAdd($sessionToken: String!, $content: String!) {
    chatVisitorMessageAdd(sessionToken: $sessionToken, content: $content) {
      message {
        createdAt
      }
    }
  }
`

const PAGE_CHANGE = `
  mutation chatVisitorPageChange($sessionToken: String!, $url: String!) {
    chatVisitorPageChange(sessionToken: $sessionToken, url: $url) {
      success
    }
  }
`

const TYPING = sessionOperation('chatVisitorTyping')
const HEARTBEAT = sessionOperation('chatVisitorHeartbeat')
const LEAVE = sessionOperation('chatVisitorLeave')
const END = sessionOperation('chatVisitorEnd')

const UPDATES = `
  subscription chatVisitorSessionUpdates($sessionToken: String!) {
    chatVisitorSessionUpdates(sessionToken: $sessionToken) {
      position
      agent {
        name
        avatar
      }
      message {
        content
        createdAt
        fromAgent
      }
      typing
      leftBy
      closedBy
      notice
      heartbeatRequested
    }
  }
`

export const startSession = async (cable: GraphqlCable, topicId: number, url: string) => {
  const data = await cable.execute<{
    chatVisitorStart: { sessionToken: string; position: number }
  }>(START, { topicId, url })

  return data.chatVisitorStart
}

// Closes a session nothing is subscribed to (any more).
export const endSession = (cable: GraphqlCable, sessionToken: string) =>
  cable.execute(END, { sessionToken }).then(
    () => undefined,
    () => undefined,
  )

const messageKey = ({ content, createdAt }: Message) => `${createdAt} ${content}`

// The chat of the visitor on the server: what happens in it, and what the visitor does in it.
export class ChatSession {
  private subscription?: CableSubscription

  private heartbeatTimer?: ReturnType<typeof setInterval>

  private typingSentAt = 0

  private outbox: Promise<unknown> = Promise.resolve()

  // What the visitor sent and the server did not answer yet, in its order. A state that is answered
  // meanwhile lacks it.
  readonly unanswered: string[] = []

  private page?: string

  // Messages of the agent that the state told of, and that their own update may still follow.
  private readonly told = new Map<string, number>()

  // Messages of the agent whose update arrived while the state was asked. A state the server read
  // before them lacks them, and their update does not come again.
  private arrived?: Message[]

  private stateTimer?: ReturnType<typeof setTimeout>

  private ending = false

  constructor(
    private readonly cable: GraphqlCable,
    private readonly topicId: number,
    readonly token: string,
    private readonly handlers: SessionHandlers,
  ) {}

  connect() {
    const sessionToken = this.token

    this.subscription = this.cable.subscribe<{ chatVisitorSessionUpdates?: SessionUpdate | null }>(
      UPDATES,
      { sessionToken },
      {
        subscribed: (reconnected) => this.listening && this.onSubscribed(reconnected),
        update: (data) => this.listening && this.onUpdate(data.chatVisitorSessionUpdates),
        error: (error) => this.onError(error),
        disconnected: () => this.listening && this.handlers.connectionLost(),
      },
    )

    this.heartbeatTimer = setInterval(() => this.heartbeat(), HEARTBEAT_INTERVAL)
  }

  heartbeat() {
    this.send(HEARTBEAT)
  }

  // The page unloads. The server closes the session unless a beat follows, e.g. of the next page.
  leave() {
    this.send(LEAVE)
  }

  typing() {
    if (Date.now() - this.typingSentAt < TYPING_INTERVAL) return

    this.typingSentAt = Date.now()
    this.send(TYPING)
  }

  // What happened is asked anew, e.g. when the agent writes in a chat whose start was missed.
  catchUp(reconnected = false) {
    clearTimeout(this.stateTimer)

    // Between the messages: the answer holds those sent before. Those sent while it is asked wait
    // for it, see unanswered.
    this.outbox = this.outbox
      // Stopped meanwhile, the question would connect the closed cable anew.
      .then(() => (this.listening ? this.currentState() : undefined))
      .then(
        (state) => {
          if (!state || !this.listening) return

          this.handlers.state(state, reconnected)
        },
        (error: Error) => {
          this.onError(error)

          // Without the state a visitor whose connection is back could not write again.
          if (this.listening) {
            this.stateTimer = setTimeout(() => this.catchUp(reconnected), STATE_RETRY_DELAY)
          }
        },
      )
  }

  // Told once the session is subscribed, a page that just loaded is not yet.
  pageChanged(url: string) {
    this.page = url
  }

  hashChanged(url: string) {
    // Not subscribed yet, the page that is told then is this one.
    if (this.page) this.page = url
    else this.send(PAGE_CHANGE, { url })
  }

  // One after the other: the server works on the operations of a connection side by side, so two
  // messages sent at once could change places.
  sendMessage(content: string) {
    const sessionToken = this.token

    this.unanswered.push(content)

    this.outbox = this.outbox
      .then(() => this.cable.execute(MESSAGE_ADD, { sessionToken, content }))
      .catch((error: Error) => this.onError(error))
      .finally(() => {
        this.unanswered.shift()
      })
  }

  // Stops listening, the session itself stays as it is.
  stop() {
    this.clearTimers()
    this.subscription?.unsubscribe()
    this.subscription = undefined
  }

  // The subscription stays until the end is answered, though nothing is handed on any more: a page
  // that unloads meanwhile can still tell so over its channel, the only one already confirmed.
  end() {
    this.ending = true
    this.clearTimers()

    return this.outbox.then(() => endSession(this.cable, this.token)).finally(() => this.stop())
  }

  private get listening() {
    return Boolean(this.subscription) && !this.ending
  }

  private clearTimers() {
    clearInterval(this.heartbeatTimer)
    clearTimeout(this.stateTimer)
  }

  private send(query: string, variables: Record<string, unknown> = {}) {
    this.subscription?.send(query, { sessionToken: this.token, ...variables })
  }

  private onSubscribed(reconnected: boolean) {
    this.heartbeat()

    if (this.page) {
      this.send(PAGE_CHANGE, { url: this.page })
      this.page = undefined
    }

    clearTimeout(this.stateTimer)
    this.stateTimer = setTimeout(() => this.catchUp(reconnected), STREAM_READY_DELAY)
  }

  private async currentState() {
    const arrived: Message[] = []

    this.arrived = arrived

    try {
      const state = await fetchState(this.cable, this.topicId, this.token)

      this.rememberTold(state.messages ?? [])

      // Those the state holds are told for good, the others follow it: they are newer.
      const missing = arrived.filter((message) => !this.toldOf(message))

      if (!missing.length) return state

      return { ...state, messages: [...(state.messages ?? []), ...missing] }
    } finally {
      this.arrived = undefined
    }
  }

  private rememberTold(messages: Message[]) {
    this.told.clear()

    messages
      .filter(({ fromAgent }) => fromAgent)
      .forEach((message) => {
        const key = messageKey(message)

        this.told.set(key, (this.told.get(key) ?? 0) + 1)
      })
  }

  private onUpdate(update: SessionUpdate | null | undefined) {
    if (!update) return

    if (update.heartbeatRequested) this.heartbeat()
    if (typeof update.position === 'number') this.handlers.position(update.position)
    if (update.agent) this.handlers.accepted(update.agent)
    if (update.message) this.onMessage(update.message)
    if (update.typing) this.handlers.typing()
    if (update.notice) this.handlers.notice(update.notice)

    const closedBy = update.closedBy ?? update.leftBy

    if (typeof closedBy === 'string') this.handlers.closed(closedBy)
  }

  private onMessage(message: Message) {
    // The visitor's own message is shown since it was sent.
    if (!message.fromAgent) return

    this.arrived?.push(message)

    if (this.toldOf(message)) return

    this.handlers.message(message)
  }

  // Every message the state told of stands for one update.
  private toldOf(message: Message) {
    const key = messageKey(message)
    const count = this.told.get(key)

    if (!count) return false

    this.told.set(key, count - 1)

    return true
  }

  private onError(error: Error) {
    // What still fails after the end must not be taken for the chat that followed.
    if (!this.listening) return

    if (error instanceof GraphqlError && error.type === 'ActiveRecord::RecordNotFound') {
      this.handlers.gone()
      return
    }

    this.handlers.error(error)
  }
}
