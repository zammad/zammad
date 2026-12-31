// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { GraphqlError, type GraphqlCable, type SubscriptionHandlers } from '../cable.ts'
import { ChatSession, endSession, startSession, type SessionHandlers } from '../session.ts'

import type { VisitorState } from '../availability.ts'
import type { Mock } from 'vitest'

type Variables = Record<string, unknown>

const operationName = (query: string) => /^\s*\w+ (\w+)/.exec(query)?.[1] as string

const notFound = () =>
  new GraphqlError([
    {
      message: 'Could not find the chat session.',
      extensions: { type: 'ActiveRecord::RecordNotFound' },
    },
  ])

describe('ChatSession', () => {
  let state: VisitorState
  let executed: { name: string; variables: Variables }[]
  let sent: { name: string; variables: Variables }[]
  let answers: Record<string, () => Promise<unknown>>
  let subscription: {
    variables: Variables
    handlers: SubscriptionHandlers<unknown>
    unsubscribe: ReturnType<typeof vi.fn>
  }
  let cable: GraphqlCable
  let handlers: { [Name in keyof SessionHandlers]: Mock<SessionHandlers[Name]> }
  let session: ChatSession

  const update = (data: Variables) =>
    subscription.handlers.update({ chatVisitorSessionUpdates: data })

  const subscribed = async (reconnected = false) => {
    subscription.handlers.subscribed?.(reconnected)

    await vi.advanceTimersByTimeAsync(1_000)
  }

  const names = (operations: { name: string }[]) => operations.map(({ name }) => name)

  const agentMessage = (content: string, createdAt = '2026-01-05T09:00:00Z') => ({
    content,
    createdAt,
    fromAgent: true,
  })

  beforeEach(() => {
    vi.useFakeTimers()

    state = { state: 'waiting', position: 1 }
    executed = []
    sent = []
    answers = {}

    cable = {
      execute: vi.fn((query: string, variables: Variables) => {
        const name = operationName(query)

        executed.push({ name, variables })

        if (answers[name]) return answers[name]()
        if (name === 'chatVisitorState') return Promise.resolve({ chatVisitorState: state })

        return Promise.resolve({ [name]: { success: true } })
      }),
      subscribe: vi.fn(
        (query: string, variables: Variables, given: SubscriptionHandlers<unknown>) => {
          subscription = { variables, handlers: given, unsubscribe: vi.fn() }

          return {
            send: (operation: string, operationVariables: Variables) => {
              sent.push({ name: operationName(operation), variables: operationVariables })
            },
            unsubscribe: subscription.unsubscribe,
          }
        },
      ),
    } as unknown as GraphqlCable

    handlers = {
      position: vi.fn(),
      accepted: vi.fn(),
      message: vi.fn(),
      typing: vi.fn(),
      notice: vi.fn(),
      closed: vi.fn(),
      state: vi.fn(),
      gone: vi.fn(),
      connectionLost: vi.fn(),
      error: vi.fn(),
    }

    session = new ChatSession(cable, 7, 'visitor-token', handlers)
    session.connect()
  })

  afterEach(() => {
    session.stop()
    vi.useRealTimers()
  })

  describe('listening', () => {
    it('subscribes to what happens in the session, named by its token', () => {
      expect(cable.subscribe).toHaveBeenCalledWith(
        expect.stringContaining('subscription chatVisitorSessionUpdates'),
        { sessionToken: 'visitor-token' },
        expect.anything(),
      )
    })

    it('asks for the state once the server took the subscription, and hands it on', async () => {
      await subscribed()

      expect(executed).toEqual([
        { name: 'chatVisitorState', variables: { topicId: 7, sessionToken: 'visitor-token' } },
      ])
      expect(handlers.state).toHaveBeenCalledExactlyOnceWith(state, false)
    })

    it('asks for the state only once the stream of the subscription surely listens', async () => {
      subscription.handlers.subscribed?.(false)

      await vi.advanceTimersByTimeAsync(900)

      expect(executed).toEqual([])

      await vi.advanceTimersByTimeAsync(100)

      expect(names(executed)).toEqual(['chatVisitorState'])
    })

    it('asks for the state after the messages on their way, so that it holds them', async () => {
      let answerMessage = () => {}

      answers.chatVisitorMessageAdd = () =>
        new Promise<void>((resolve) => {
          answerMessage = resolve
        })

      session.sendMessage('Hi')

      await subscribed()

      expect(names(executed)).toEqual(['chatVisitorMessageAdd'])

      answerMessage()

      await vi.advanceTimersByTimeAsync(0)

      expect(names(executed)).toEqual(['chatVisitorMessageAdd', 'chatVisitorState'])
    })

    it('sends a message written meanwhile only once the state was handed on', async () => {
      let answerState = () => {}

      answers.chatVisitorState = () =>
        new Promise((resolve) => {
          answerState = () => resolve({ chatVisitorState: state })
        })

      await subscribed()

      session.sendMessage('Hi')

      await vi.advanceTimersByTimeAsync(0)

      expect(names(executed)).toEqual(['chatVisitorState'])

      answerState()

      await vi.advanceTimersByTimeAsync(0)

      expect(handlers.state).toHaveBeenCalledOnce()
      expect(names(executed)).toEqual(['chatVisitorState', 'chatVisitorMessageAdd'])
    })

    it('names what the visitor sent until the server answered it', async () => {
      let answerMessage = () => {}

      answers.chatVisitorMessageAdd = () =>
        new Promise<void>((resolve) => {
          answerMessage = resolve
        })

      session.sendMessage('Hi')

      await vi.advanceTimersByTimeAsync(0)

      expect(session.unanswered).toEqual(['Hi'])

      answerMessage()

      await vi.advanceTimersByTimeAsync(0)

      expect(session.unanswered).toEqual([])
    })

    it('asks for the state when told to catch up', async () => {
      session.catchUp()

      await vi.advanceTimersByTimeAsync(0)

      expect(names(executed)).toEqual(['chatVisitorState'])
      expect(handlers.state).toHaveBeenCalledExactlyOnceWith(state, false)
    })

    it('asks for the state again after the connection was lost, to catch up on what was missed', async () => {
      await subscribed()

      subscription.handlers.disconnected?.()

      expect(handlers.connectionLost).toHaveBeenCalledOnce()

      state = { state: 'running', agent: { name: 'Anna' }, messages: [] }

      await subscribed(true)

      expect(names(executed)).toEqual(['chatVisitorState', 'chatVisitorState'])
      expect(handlers.state).toHaveBeenLastCalledWith(state, true)
    })

    it('asks for the state again when the server did not answer, as after the reconnect before', async () => {
      await subscribed()

      subscription.handlers.disconnected?.()

      const error = new Error('no answer from the server')

      answers.chatVisitorState = () => Promise.reject(error)

      await subscribed(true)

      expect(handlers.error).toHaveBeenCalledExactlyOnceWith(error)
      expect(handlers.state).toHaveBeenCalledOnce()

      delete answers.chatVisitorState

      await vi.advanceTimersByTimeAsync(5_000)

      expect(names(executed)).toEqual(['chatVisitorState', 'chatVisitorState', 'chatVisitorState'])
      expect(handlers.state).toHaveBeenLastCalledWith(state, true)
    })

    it('asks no more for a state whose answer fails to come once it was stopped', async () => {
      let fail = () => {}

      answers.chatVisitorState = () =>
        new Promise((_resolve, reject) => {
          fail = () => reject(new Error('no answer from the server'))
        })

      await subscribed()

      session.stop()
      fail()

      await vi.advanceTimersByTimeAsync(60_000)

      expect(names(executed)).toEqual(['chatVisitorState'])
      expect(handlers.error).not.toHaveBeenCalled()
    })

    it('asks for no state that it was told to catch up on before it was stopped', async () => {
      let answer = () => {}

      answers.chatVisitorState = () =>
        new Promise((resolve) => {
          answer = () => resolve({ chatVisitorState: state })
        })

      session.catchUp()
      session.catchUp()

      await vi.advanceTimersByTimeAsync(0)

      session.stop()
      answer()

      await vi.advanceTimersByTimeAsync(0)

      expect(names(executed)).toEqual(['chatVisitorState'])
      expect(handlers.state).not.toHaveBeenCalled()
    })

    it('hands on the position, the agent who accepts, typing and messages of the agent', () => {
      update({ position: 3 })
      update({ agent: { name: 'Anna', avatar: null } })
      update({ typing: true })
      update({ message: agentMessage('Hello') })

      expect(handlers.position).toHaveBeenCalledExactlyOnceWith(3)
      expect(handlers.accepted).toHaveBeenCalledExactlyOnceWith({ name: 'Anna', avatar: null })
      expect(handlers.typing).toHaveBeenCalledOnce()
      expect(handlers.message).toHaveBeenCalledExactlyOnceWith(agentMessage('Hello'))
    })

    it('hands on a notice of the server', () => {
      update({ notice: 'Conversation is transferred into another chat. Please stay tuned.' })

      expect(handlers.notice).toHaveBeenCalledExactlyOnceWith(
        'Conversation is transferred into another chat. Please stay tuned.',
      )
    })

    it('hands on nothing for the answers of the server that are no update', () => {
      subscription.handlers.update({ chatVisitorHeartbeat: { success: true } })
      update({
        position: null,
        agent: null,
        message: null,
        typing: null,
        closedBy: null,
        notice: null,
      })

      Object.values(handlers).forEach((handler) => expect(handler).not.toHaveBeenCalled())
    })

    it('ignores the message of the visitor, which is shown since it was sent', () => {
      update({ message: { content: 'Hi', createdAt: '2026-01-05T09:00:00Z', fromAgent: false } })

      expect(handlers.message).not.toHaveBeenCalled()
    })

    it.each(['closedBy', 'leftBy'])('tells who ended the session for %s', (field) => {
      update({ [field]: 'Anna Agent' })

      expect(handlers.closed).toHaveBeenCalledExactlyOnceWith('Anna Agent')
    })

    it('hands on a message only once that the state told of before its update arrived', async () => {
      state = { state: 'running', agent: { name: 'Anna' }, messages: [agentMessage('Hello')] }

      await subscribed()

      update({ message: agentMessage('Hello') })

      expect(handlers.message).not.toHaveBeenCalled()

      update({ message: agentMessage('Hello') })
      update({ message: agentMessage('Hello', '2026-01-05T09:00:05Z') })

      expect(handlers.message).toHaveBeenCalledTimes(2)
    })

    describe('while the state is asked', () => {
      let answerState: (messages: VisitorState['messages']) => void

      beforeEach(async () => {
        answers.chatVisitorState = () =>
          new Promise((resolve) => {
            answerState = (messages) =>
              resolve({
                chatVisitorState: { state: 'running', agent: { name: 'Anna' }, messages },
              })
          })

        await subscribed()
      })

      it('adds a message of the agent to the state that the server read before it', async () => {
        update({ message: agentMessage('And you?', '2026-01-05T09:00:05Z') })

        expect(handlers.message).toHaveBeenCalledOnce()

        answerState([agentMessage('Hello')])

        await vi.advanceTimersByTimeAsync(0)

        expect(handlers.state).toHaveBeenCalledExactlyOnceWith(
          {
            state: 'running',
            agent: { name: 'Anna' },
            messages: [agentMessage('Hello'), agentMessage('And you?', '2026-01-05T09:00:05Z')],
          },
          false,
        )
        expect(handlers.message).toHaveBeenCalledOnce()
      })

      it('hands on the state as it is when it holds the message that arrived', async () => {
        update({ message: agentMessage('Hello') })

        answerState([agentMessage('Hello')])

        await vi.advanceTimersByTimeAsync(0)

        expect(handlers.state).toHaveBeenCalledExactlyOnceWith(
          expect.objectContaining({ messages: [agentMessage('Hello')] }),
          false,
        )
      })

      it('hands on a message again that is the same as one that arrived, as its update came already', async () => {
        update({ message: agentMessage('Hello') })

        answerState([agentMessage('Hello')])

        await vi.advanceTimersByTimeAsync(0)

        update({ message: agentMessage('Hello') })

        expect(handlers.message).toHaveBeenCalledTimes(2)
      })

      it('adds no message to the next state that arrived before it was asked', async () => {
        answerState([agentMessage('Hello')])

        await vi.advanceTimersByTimeAsync(0)

        update({ message: agentMessage('And you?', '2026-01-05T09:00:05Z') })

        session.catchUp()

        await vi.advanceTimersByTimeAsync(0)

        answerState([agentMessage('Hello'), agentMessage('And you?', '2026-01-05T09:00:05Z')])

        await vi.advanceTimersByTimeAsync(0)

        expect(handlers.state).toHaveBeenLastCalledWith(
          expect.objectContaining({
            messages: [agentMessage('Hello'), agentMessage('And you?', '2026-01-05T09:00:05Z')],
          }),
          false,
        )
      })
    })

    it('tells that the session is gone when the server no longer finds it', () => {
      subscription.handlers.error?.(notFound())

      expect(handlers.gone).toHaveBeenCalledOnce()
      expect(handlers.error).not.toHaveBeenCalled()
    })

    it('hands on any other error', () => {
      const error = new Error('the server refused the connection')

      subscription.handlers.error?.(error)

      expect(handlers.error).toHaveBeenCalledExactlyOnceWith(error)
      expect(handlers.gone).not.toHaveBeenCalled()
    })
  })

  describe('staying alive', () => {
    it('beats at once when subscribed, then every half minute', async () => {
      expect(sent).toEqual([])

      await subscribed()

      expect(sent).toEqual([
        { name: 'chatVisitorHeartbeat', variables: { sessionToken: 'visitor-token' } },
      ])

      await vi.advanceTimersByTimeAsync(28_000)

      expect(names(sent)).toEqual(['chatVisitorHeartbeat'])

      await vi.advanceTimersByTimeAsync(92_000)

      expect(names(sent)).toEqual([
        'chatVisitorHeartbeat',
        'chatVisitorHeartbeat',
        'chatVisitorHeartbeat',
        'chatVisitorHeartbeat',
        'chatVisitorHeartbeat',
      ])
    })

    it('beats when the server asks whether the visitor is still there', () => {
      update({ heartbeatRequested: true })

      expect(names(sent)).toEqual(['chatVisitorHeartbeat'])
    })

    it('tells the server that the page is left', () => {
      session.leave()

      expect(sent).toEqual([
        { name: 'chatVisitorLeave', variables: { sessionToken: 'visitor-token' } },
      ])
    })

    it('no longer beats once it was stopped', async () => {
      await subscribed()

      session.stop()
      sent = []

      await vi.advanceTimersByTimeAsync(120_000)
      session.heartbeat()

      expect(sent).toEqual([])
      expect(subscription.unsubscribe).toHaveBeenCalledOnce()
    })
  })

  describe('what the visitor does', () => {
    it('tells the page the chat went on with, once it is subscribed', async () => {
      session.pageChanged('https://website.example.com/pricing')

      expect(sent).toEqual([])

      await subscribed()
      await subscribed(true)

      expect(sent.filter(({ name }) => name === 'chatVisitorPageChange')).toEqual([
        {
          name: 'chatVisitorPageChange',
          variables: {
            sessionToken: 'visitor-token',
            url: 'https://website.example.com/pricing',
          },
        },
      ])
    })

    it('tells only the page the visitor moved on to before the session was subscribed', async () => {
      session.pageChanged('https://website.example.com/pricing')
      session.hashChanged('https://website.example.com/pricing#contact')

      expect(sent).toEqual([])

      await subscribed()

      expect(sent.filter(({ name }) => name === 'chatVisitorPageChange')).toEqual([
        {
          name: 'chatVisitorPageChange',
          variables: {
            sessionToken: 'visitor-token',
            url: 'https://website.example.com/pricing#contact',
          },
        },
      ])
    })

    it('tells a page the visitor moves on to at once', () => {
      session.hashChanged('https://website.example.com/#contact')

      expect(sent).toEqual([
        {
          name: 'chatVisitorPageChange',
          variables: { sessionToken: 'visitor-token', url: 'https://website.example.com/#contact' },
        },
      ])
    })

    it('tells that the visitor types, at most every one and a half seconds', async () => {
      session.typing()
      session.typing()

      await vi.advanceTimersByTimeAsync(1_400)

      session.typing()

      expect(names(sent)).toEqual(['chatVisitorTyping'])

      await vi.advanceTimersByTimeAsync(100)

      session.typing()

      expect(names(sent)).toEqual(['chatVisitorTyping', 'chatVisitorTyping'])
    })

    it('sends a message only when the one before is answered, so they keep their order', async () => {
      let answerFirst = () => {}

      answers.chatVisitorMessageAdd = () =>
        new Promise<void>((resolve) => {
          answerFirst = resolve
        })

      session.sendMessage('First')
      session.sendMessage('Second')

      await vi.advanceTimersByTimeAsync(0)

      expect(executed).toEqual([
        {
          name: 'chatVisitorMessageAdd',
          variables: { sessionToken: 'visitor-token', content: 'First' },
        },
      ])

      delete answers.chatVisitorMessageAdd
      answerFirst()

      await vi.advanceTimersByTimeAsync(0)

      expect(executed.map(({ variables }) => variables.content)).toEqual(['First', 'Second'])
    })

    it('goes on with the next message when one fails, and tells of the failure', async () => {
      const error = new Error('no answer from the server')

      answers.chatVisitorMessageAdd = () => Promise.reject(error)

      session.sendMessage('First')

      await vi.advanceTimersByTimeAsync(0)

      delete answers.chatVisitorMessageAdd

      session.sendMessage('Second')

      await vi.advanceTimersByTimeAsync(0)

      expect(handlers.error).toHaveBeenCalledExactlyOnceWith(error)
      expect(executed.map(({ variables }) => variables.content)).toEqual(['First', 'Second'])
    })

    it('tells that the session is gone when a message is sent to a closed one', async () => {
      answers.chatVisitorMessageAdd = () => Promise.reject(notFound())

      session.sendMessage('Hello?')

      await vi.advanceTimersByTimeAsync(0)

      expect(handlers.gone).toHaveBeenCalledOnce()
    })
  })

  describe('ending', () => {
    it('stops listening and closes the session, after the messages on their way', async () => {
      session.sendMessage('Bye')

      await session.end()

      expect(subscription.unsubscribe).toHaveBeenCalledOnce()
      expect(executed).toEqual([
        {
          name: 'chatVisitorMessageAdd',
          variables: { sessionToken: 'visitor-token', content: 'Bye' },
        },
        { name: 'chatVisitorEnd', variables: { sessionToken: 'visitor-token' } },
      ])
    })

    it('keeps the subscription until the end is answered, so that leaving the page is still told', async () => {
      let answer = () => {}

      answers.chatVisitorEnd = () =>
        new Promise((resolve) => {
          answer = () => resolve({ chatVisitorEnd: { success: true } })
        })

      const ending = session.end()

      await vi.advanceTimersByTimeAsync(0)

      session.leave()

      expect(sent).toEqual([
        { name: 'chatVisitorLeave', variables: { sessionToken: 'visitor-token' } },
      ])
      expect(subscription.unsubscribe).not.toHaveBeenCalled()

      answer()
      await ending

      expect(subscription.unsubscribe).toHaveBeenCalledOnce()
    })

    it('hands on nothing and beats no more while the end is on its way', async () => {
      answers.chatVisitorEnd = () => new Promise(() => {})

      void session.end()

      await subscribed(true)
      update({ closedBy: 'Anna Agent', message: agentMessage('Bye') })
      subscription.handlers.disconnected?.()
      subscription.handlers.error?.(notFound())

      await vi.advanceTimersByTimeAsync(60_000)

      Object.values(handlers).forEach((handler) => expect(handler).not.toHaveBeenCalled())
      expect(names(sent)).toEqual([])
      expect(names(executed)).toEqual(['chatVisitorEnd'])
    })

    it('tells of nothing that fails after it', async () => {
      answers.chatVisitorMessageAdd = () => Promise.reject(notFound())

      session.sendMessage('Bye')

      await session.end()

      expect(handlers.gone).not.toHaveBeenCalled()
      expect(handlers.error).not.toHaveBeenCalled()
    })

    it('is over as well when the server does not answer', async () => {
      answers.chatVisitorEnd = () => Promise.reject(new Error('no answer from the server'))

      await expect(session.end()).resolves.toBeUndefined()
    })
  })

  describe('without a session object', () => {
    it('starts a session for a topic, on the page the visitor is on', async () => {
      answers.chatVisitorStart = () =>
        Promise.resolve({ chatVisitorStart: { sessionToken: 'new-token', position: 4 } })

      const started = await startSession(cable, 7, 'https://website.example.com/')

      expect(started).toEqual({ sessionToken: 'new-token', position: 4 })
      expect(executed).toEqual([
        {
          name: 'chatVisitorStart',
          variables: { topicId: 7, url: 'https://website.example.com/' },
        },
      ])
    })

    it('ends a session by its token', async () => {
      await endSession(cable, 'other-token')

      expect(executed).toEqual([
        { name: 'chatVisitorEnd', variables: { sessionToken: 'other-token' } },
      ])
    })
  })
})
