// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { GraphqlCable, type SubscriptionHandlers } from '../../cable.ts'

import type { VisitorState } from '../../availability.ts'

type Variables = Record<string, unknown>

const operationName = (query: string) => /^\s*\w+ (\w+)/.exec(query)?.[1] as string

// Zammad as the widget sees it through its (mocked) cable.
export const fakeServer = () => {
  const calls: { name: string; variables: Variables }[] = []
  let stateHeld: Promise<void> | undefined

  const server = {
    // What a visitor without a session is told, and what the one with a session is.
    state: { state: 'online' } as VisitorState,
    sessionState: undefined as VisitorState | undefined,
    token: 'visitor-token',
    position: 2,
    // Why Zammad refuses to start a chat, if it does.
    startError: undefined as Error | undefined,
    handlers: undefined as SubscriptionHandlers<unknown> | undefined,
    unsubscribe: vi.fn(),
    // The variables of every run of an operation, in their order.
    runs: (name: string) =>
      calls.filter((call) => call.name === name).map((call) => call.variables),
    names: () => calls.map((call) => call.name),
    // Keeps the answers to the state back, as a slow connection does, until the returned function is called.
    holdState: () => {
      let release = () => {}

      stateHeld = new Promise((resolve) => {
        release = resolve
      })

      return release
    },
    confirmSubscription: (reconnected = false) => server.handlers?.subscribed?.(reconnected),
    update: (update: Variables) => server.handlers?.update({ chatVisitorSessionUpdates: update }),
  }

  vi.mocked(GraphqlCable.prototype.execute).mockImplementation(async (query, variables = {}) => {
    const name = operationName(query)

    calls.push({ name, variables })

    if (name === 'chatVisitorState') {
      const state = variables.sessionToken ? (server.sessionState ?? server.state) : server.state

      await stateHeld

      return { chatVisitorState: state } as never
    }

    if (name === 'chatVisitorEnd') server.sessionState = undefined

    if (name === 'chatVisitorStart') {
      if (server.startError) throw server.startError

      server.sessionState = { state: 'waiting', position: server.position }

      return {
        chatVisitorStart: { sessionToken: server.token, position: server.position },
      } as never
    }

    return { [name]: { success: true } } as never
  })

  vi.mocked(GraphqlCable.prototype.subscribe).mockImplementation((query, variables, handlers) => {
    calls.push({ name: operationName(query), variables })

    server.handlers = handlers as SubscriptionHandlers<unknown>

    return {
      send: (operation, operationVariables = {}) => {
        calls.push({ name: operationName(operation), variables: operationVariables })
      },
      unsubscribe: server.unsubscribe,
    }
  })

  return server
}
