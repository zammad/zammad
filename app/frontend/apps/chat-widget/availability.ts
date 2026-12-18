// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { GraphqlCable } from './cable.ts'

export interface Agent {
  name: string
  avatar?: string | null
}

export interface Message {
  content: string
  createdAt: string
  fromAgent: boolean
}

export interface VisitorState {
  state: 'disabled' | 'unavailable' | 'offline' | 'queue_full' | 'online' | 'waiting' | 'running'
  queueSize?: number | null
  position?: number | null
  agent?: Agent | null
  messages?: Message[] | null
}

// The server writes the variables of an operation to its log, except those it knows as secret by
// their name: the token must only ever travel as "sessionToken".
const query = `
  query chatVisitorState($topicId: Int!, $sessionToken: String) {
    chatVisitorState(topicId: $topicId, sessionToken: $sessionToken) {
      state
      queueSize
      position
      agent {
        name
        avatar
      }
      messages {
        content
        createdAt
        fromAgent
      }
    }
  }
`

export const fetchState = async (cable: GraphqlCable, topicId: number, sessionToken?: string) => {
  const data = await cable.execute<{ chatVisitorState: VisitorState }>(query, {
    topicId,
    sessionToken,
  })

  return data.chatVisitorState
}

// The wording of the old widget, which websites may go by in their onError callback. It is their
// interface and not shown to the visitor, so it is not translated.
/* eslint-disable zammad/zammad-detect-translatable-string */
export const connectionLostMessage = 'Connection lost...'

export const unavailableMessage = ({ state, queueSize }: VisitorState) => {
  switch (state) {
    case 'offline':
      return 'Zammad Chat: No agent online'
    case 'disabled':
      return 'Zammad Chat: Chat is disabled'
    case 'queue_full':
      return `Zammad Chat: Too many clients in queue. Clients in queue: ${queueSize}`
    default:
      return 'Zammad Chat: Chat is not available'
  }
}
/* eslint-enable zammad/zammad-detect-translatable-string */
