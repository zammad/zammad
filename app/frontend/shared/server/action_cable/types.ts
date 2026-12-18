// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

declare module '@rails/actioncable' {
  export interface Connection {
    events: {
      open: () => void
      close: () => void
    }
    reopen: () => void
    reopenCalled?: boolean
    webSocket?: WebSocket
    isOpen: () => boolean
    triedToReconnect: () => boolean
  }

  export interface ConnectionMonitor {
    reconnectionBackoffRate: number
  }

  export interface Subscription {
    perform: (action: string, data?: object) => boolean
    unsubscribe: () => void
  }

  export interface SubscriptionCallbacks {
    connected?: () => void
    disconnected?: () => void
    rejected?: () => void
    received?(data: unknown): void
  }

  export interface Consumer {
    connection: Connection
    subscriptions: {
      create: (channel: string | object, callbacks?: SubscriptionCallbacks) => Subscription
    }
    connect: () => boolean
    disconnect: () => void
  }

  export const Connection: {
    prototype: Connection
    reopenDelay: number
  }

  export const ConnectionMonitor: ConnectionMonitor

  export const createConsumer: (url?: string) => Consumer

  export const adapters: { logger: Console }
  export const logger: { enabled: boolean }
}
