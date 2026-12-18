// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createConsumer, type Consumer } from '@rails/actioncable'

type Variables = Record<string, unknown>

interface GraphqlResult<TData> {
  data?: TData | null
  errors?: { message: string; extensions?: { type?: string } }[]
}

interface Payload<TData> {
  result: GraphqlResult<TData>
  more?: boolean
}

export class GraphqlError extends Error {
  constructor(readonly errors: NonNullable<GraphqlResult<unknown>['errors']>) {
    super(errors[0]?.message)
  }

  // The class of the error on the server, the texts of the widget are its own.
  get type() {
    return this.errors[0]?.extensions?.type
  }
}

export interface SubscriptionHandlers<TData> {
  // The server took the subscription, also anew after the connection was lost.
  subscribed?: (reconnected: boolean) => void
  update: (data: TData) => void
  // An operation of the channel failed, the subscription itself included.
  error?: (error: Error) => void
  disconnected?: () => void
}

export interface CableSubscription {
  // Runs an operation whose answer nobody waits for.
  send: (query: string, variables?: Variables) => void
  unsubscribe: () => void
}

// GraphQL over the cable of Zammad, the only way in for another website. Every operation gets a
// channel of its own, which is what tells the answers apart: they carry no reference to their request.
export class GraphqlCable {
  private consumer?: Consumer

  private channelCount = 0

  private readonly aborts = new Set<() => void>()

  constructor(
    private readonly address: string,
    private readonly timeout = 15_000,
  ) {}

  execute<TData>(query: string, variables: Variables = {}): Promise<TData> {
    return new Promise((resolve, reject) => {
      let sent = false
      let release = () => {}

      const fail = (reason: string) => {
        release()
        reject(new Error(reason))
      }

      const abort = () => fail('the connection was closed')

      // Without it, an address that never answers would leave the widget waiting for good.
      const timer = setTimeout(() => fail('no answer from the server'), this.timeout)

      const channel = this.channel({
        connected: () => {
          // After a reconnect the server no longer knows the operation, its answer never comes.
          if (sent) {
            fail('the connection was interrupted')
            return
          }

          sent = true
          channel.perform('execute', { query, variables })
        },
        rejected: () => fail('the server refused the connection'),
        received: ({ result }: Payload<TData>) => {
          release()

          if (result.errors?.length || !result.data) {
            reject(new GraphqlError(result.errors ?? []))
          } else {
            resolve(result.data)
          }
        },
      })

      this.aborts.add(abort)

      release = () => {
        this.aborts.delete(abort)
        clearTimeout(timer)
        channel.unsubscribe()
      }
    })
  }

  // The server drops a subscription together with its connection, so the operation is run again
  // every time the channel is connected.
  subscribe<TData>(
    query: string,
    variables: Variables,
    handlers: SubscriptionHandlers<TData>,
  ): CableSubscription {
    let connectedBefore = false
    let confirmed = false

    const channel = this.channel({
      connected: () => {
        confirmed = false
        channel.perform('execute', { query, variables })
      },
      disconnected: () => handlers.disconnected?.(),
      rejected: () => handlers.error?.(new Error('the server refused the connection')),
      received: ({ result, more }: Payload<TData>) => {
        if (result.errors?.length) {
          handlers.error?.(new GraphqlError(result.errors))
          return
        }

        // Only the answer to a subscription says that more will follow.
        if (more && !confirmed) {
          confirmed = true
          handlers.subscribed?.(connectedBefore)
          connectedBefore = true
        }

        if (result.data) handlers.update(result.data)
      },
    })

    return {
      // The channel is subscribed already: an operation of a channel of its own would first wait
      // for its confirmation, for which a page that unloads has no time.
      send: (operation, operationVariables = {}) => {
        channel.perform('execute', { query: operation, variables: operationVariables })
      },
      unsubscribe: () => channel.unsubscribe(),
    }
  }

  close() {
    const { consumer } = this

    if (!consumer) return

    this.consumer = undefined
    ;[...this.aborts].forEach((abort) => abort())

    consumer.disconnect()

    // ActionCable leaves a socket alone that is still connecting, so it is closed once it is open.
    if (!consumer.connection.isOpen()) {
      consumer.connection.webSocket?.addEventListener('open', () => consumer.disconnect())
    }
  }

  private channel(callbacks: Parameters<Consumer['subscriptions']['create']>[1]) {
    this.consumer ??= createConsumer(`${this.address}/cable`)
    this.channelCount += 1

    return this.consumer.subscriptions.create(
      { channel: 'GraphqlChannel', channelId: `${Date.now()}-${this.channelCount}` },
      callbacks,
    )
  }
}
