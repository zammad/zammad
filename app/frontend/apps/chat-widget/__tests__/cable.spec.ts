// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createConsumer } from '@rails/actioncable'

import { GraphqlCable, GraphqlError } from '../cable.ts'

vi.mock('@rails/actioncable')

interface Channel {
  identifier: { channel: string; channelId: string }
  callbacks: {
    connected: () => void
    disconnected: () => void
    rejected: () => void
    received: (payload: unknown) => void
  }
  perform: ReturnType<typeof vi.fn>
  unsubscribe: ReturnType<typeof vi.fn>
}

describe('GraphqlCable', () => {
  let channels: Channel[]
  let disconnect: ReturnType<typeof vi.fn>
  let socketOpen: boolean
  let socketListeners: Record<string, () => void>

  beforeEach(() => {
    channels = []
    disconnect = vi.fn()
    socketOpen = true
    socketListeners = {}

    vi.mocked(createConsumer).mockReturnValue({
      disconnect,
      connection: {
        isOpen: () => socketOpen,
        webSocket: {
          addEventListener: (name: string, listener: () => void) => {
            socketListeners[name] = listener
          },
        },
      },
      subscriptions: {
        create: (identifier: Channel['identifier'], callbacks: Channel['callbacks']) => {
          const channel = { identifier, callbacks, perform: vi.fn(), unsubscribe: vi.fn() }

          channels.push(channel)

          return channel
        },
      },
    } as unknown as ReturnType<typeof createConsumer>)
  })

  afterEach(() => {
    vi.clearAllMocks()
    vi.useRealTimers()
  })

  it('connects to the cable of Zammad', () => {
    new GraphqlCable('https://zammad.example.com').execute('query { a }')

    expect(createConsumer).toHaveBeenCalledWith('https://zammad.example.com/cable')
  })

  it('runs an operation once the channel is connected and answers with its data', async () => {
    const result = new GraphqlCable('https://zammad.example.com').execute('query { a }', { b: 1 })
    const [channel] = channels

    expect(channel.identifier.channel).toBe('GraphqlChannel')
    expect(channel.perform).not.toHaveBeenCalled()

    channel.callbacks.connected()

    expect(channel.perform).toHaveBeenCalledWith('execute', {
      query: 'query { a }',
      variables: { b: 1 },
    })

    channel.callbacks.received({ result: { data: { a: 1 } }, more: false })

    await expect(result).resolves.toEqual({ a: 1 })
    expect(channel.unsubscribe).toHaveBeenCalledOnce()
  })

  it('fails after a reconnect, which loses the answer, without running the operation again', async () => {
    const result = new GraphqlCable('https://zammad.example.com').execute('query { a }')

    channels[0].callbacks.connected()
    channels[0].callbacks.connected()

    await expect(result).rejects.toThrow('the connection was interrupted')
    expect(channels[0].perform).toHaveBeenCalledOnce()
    expect(channels[0].unsubscribe).toHaveBeenCalledOnce()
  })

  it('gives every operation a channel of its own, on one connection', () => {
    const cable = new GraphqlCable('https://zammad.example.com')

    cable.execute('query { a }')
    cable.execute('query { b }')

    expect(createConsumer).toHaveBeenCalledOnce()
    expect(channels).toHaveLength(2)
    expect(channels[0].identifier.channelId).not.toBe(channels[1].identifier.channelId)
  })

  it('fails with the errors of the answer', async () => {
    const result = new GraphqlCable('https://zammad.example.com').execute('query { a }')

    channels[0].callbacks.received({
      result: { errors: [{ message: 'Could not find the chat session.' }] },
    })

    await expect(result).rejects.toThrow(GraphqlError)
    await expect(result).rejects.toThrow('Could not find the chat session.')
  })

  it('fails when the server refuses the channel', async () => {
    const result = new GraphqlCable('https://zammad.example.com').execute('query { a }')

    channels[0].callbacks.rejected()

    await expect(result).rejects.toThrow('the server refused the connection')
  })

  it('fails when no answer arrives in time', async () => {
    vi.useFakeTimers()

    const result = new GraphqlCable('https://zammad.example.com', 5_000).execute('query { a }')
    const failure = expect(result).rejects.toThrow('no answer from the server')

    await vi.advanceTimersByTimeAsync(5_000)
    await failure

    expect(channels[0].unsubscribe).toHaveBeenCalledOnce()
  })

  it('fails the operations that wait for their answer when it is closed', async () => {
    const cable = new GraphqlCable('https://zammad.example.com')
    const result = cable.execute('query { a }')

    cable.close()

    await expect(result).rejects.toThrow('the connection was closed')
    expect(channels[0].unsubscribe).toHaveBeenCalledOnce()
  })

  it('closes a socket that was still connecting once it is open', () => {
    const cable = new GraphqlCable('https://zammad.example.com')

    cable.execute('query { a }').catch(() => {})

    socketOpen = false
    cable.close()

    expect(disconnect).toHaveBeenCalledOnce()

    socketListeners.open()

    expect(disconnect).toHaveBeenCalledTimes(2)
  })

  describe('subscription', () => {
    const subscribe = () => {
      const handlers = {
        subscribed: vi.fn(),
        update: vi.fn(),
        error: vi.fn(),
        disconnected: vi.fn(),
      }
      const subscription = new GraphqlCable('https://zammad.example.com').subscribe(
        'subscription { a }',
        { b: 1 },
        handlers,
      )

      return { handlers, subscription, channel: channels[0] }
    }

    it('runs the operation once the channel is connected, and tells when the server took it', () => {
      const { handlers, channel } = subscribe()

      expect(channel.perform).not.toHaveBeenCalled()

      channel.callbacks.connected()

      expect(channel.perform).toHaveBeenCalledWith('execute', {
        query: 'subscription { a }',
        variables: { b: 1 },
      })
      expect(handlers.subscribed).not.toHaveBeenCalled()

      channel.callbacks.received({ result: { data: { a: null } }, more: true })

      expect(handlers.subscribed).toHaveBeenCalledExactlyOnceWith(false)
    })

    it('hands on every update', () => {
      const { handlers, channel } = subscribe()

      channel.callbacks.connected()
      channel.callbacks.received({ result: { data: { a: null } }, more: true })
      channel.callbacks.received({ result: { data: { a: 1 } }, more: true })
      channel.callbacks.received({ result: { data: { a: 2 } }, more: true })

      expect(handlers.update.mock.calls).toEqual([[{ a: null }], [{ a: 1 }], [{ a: 2 }]])
      expect(handlers.subscribed).toHaveBeenCalledOnce()
    })

    it('runs the operation again after the connection was lost, which ended it on the server', () => {
      const { handlers, channel } = subscribe()

      channel.callbacks.connected()
      channel.callbacks.received({ result: { data: { a: null } }, more: true })
      channel.callbacks.disconnected()

      expect(handlers.disconnected).toHaveBeenCalledOnce()

      channel.callbacks.connected()

      expect(channel.perform).toHaveBeenCalledTimes(2)

      channel.callbacks.received({ result: { data: { a: null } }, more: true })

      expect(handlers.subscribed).toHaveBeenLastCalledWith(true)
    })

    it('runs further operations over its channel, whose answers confirm nothing', () => {
      const { handlers, subscription, channel } = subscribe()

      channel.callbacks.connected()
      subscription.send('mutation { c }', { d: 2 })

      expect(channel.perform).toHaveBeenLastCalledWith('execute', {
        query: 'mutation { c }',
        variables: { d: 2 },
      })
      expect(channels).toHaveLength(1)

      channel.callbacks.received({ result: { data: { c: true } }, more: false })

      expect(handlers.subscribed).not.toHaveBeenCalled()
    })

    it('tells of the errors of an answer, with the class of the error on the server', () => {
      const { handlers, channel } = subscribe()

      channel.callbacks.connected()
      channel.callbacks.received({
        result: {
          data: null,
          errors: [{ message: 'Gone.', extensions: { type: 'ActiveRecord::RecordNotFound' } }],
        },
        more: true,
      })

      const [[error]] = handlers.error.mock.calls

      expect(error).toBeInstanceOf(GraphqlError)
      expect(error.type).toBe('ActiveRecord::RecordNotFound')
      expect(handlers.subscribed).not.toHaveBeenCalled()
      expect(handlers.update).not.toHaveBeenCalled()
    })

    it('tells when the server refuses the channel', () => {
      const { handlers, channel } = subscribe()

      channel.callbacks.rejected()

      expect(handlers.error).toHaveBeenCalledWith(new Error('the server refused the connection'))
    })

    it('ends with its channel', () => {
      const { subscription, channel } = subscribe()

      subscription.unsubscribe()

      expect(channel.unsubscribe).toHaveBeenCalledOnce()
    })
  })

  it('connects anew after it was closed', () => {
    const cable = new GraphqlCable('https://zammad.example.com')

    cable.execute('query { a }').catch(() => {})
    cable.close()
    cable.execute('query { b }')

    expect(disconnect).toHaveBeenCalledOnce()
    expect(createConsumer).toHaveBeenCalledTimes(2)
  })
})
