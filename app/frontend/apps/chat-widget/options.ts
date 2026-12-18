// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { __ } from './i18n.ts'

export interface ZammadChatOptions {
  chatId?: number | string
  show: boolean
  target: Element
  host: string
  debug: boolean
  flat: boolean
  lang?: string
  cssAutoload: boolean
  cssUrl?: string
  fontSize?: string
  background?: string
  buttonClass: string
  inactiveClass: string
  title: string
  scrollHint: string
  /* Minutes. */
  idleTimeout: number
  inactiveTimeout: number
  waitingListTimeout: number
  onReady?: () => void
  onCloseAnimationEnd?: () => void
  onError?: (message: string) => void
  onOpenAnimationEnd?: () => void
  onConnectionReestablished?: () => void
  onSessionClosed?: (data: unknown) => void
  onConnectionEstablished?: (data: unknown) => void
  onCssLoaded?: () => void
}

const defaults = (): ZammadChatOptions => ({
  chatId: undefined,
  show: true,
  target: document.body,
  host: '',
  debug: false,
  flat: false,
  lang: undefined,
  cssAutoload: true,
  cssUrl: undefined,
  fontSize: undefined,
  background: undefined,
  buttonClass: 'open-zammad-chat',
  inactiveClass: 'is-inactive',
  title: __('<strong>Chat</strong> with us!'),
  scrollHint: __('Scroll down to see new messages'),
  idleTimeout: 6,
  inactiveTimeout: 8,
  waitingListTimeout: 4,
  onReady: undefined,
  onCloseAnimationEnd: undefined,
  onError: undefined,
  onOpenAnimationEnd: undefined,
  onConnectionReestablished: undefined,
  onSessionClosed: undefined,
  onConnectionEstablished: undefined,
  onCssLoaded: undefined,
})

// Snippets written for the old widget hand over a jQuery object.
const unwrapTarget = (target: unknown): Element | undefined => {
  if (target instanceof Element) return target

  const first = (target as { get?: (index: number) => unknown } | null)?.get?.(0)

  return first instanceof Element ? first : undefined
}

// Options that the old widget knew and this one dropped are ignored like unknown ones, so that a
// snippet written for the old widget keeps working.
export const resolveOptions = (given: Record<string, unknown> = {}): ZammadChatOptions => {
  const options = defaults()
  const known = options as unknown as Record<string, unknown>

  Object.keys(known).forEach((name) => {
    if (given[name] !== undefined && given[name] !== null) known[name] = given[name]
  })

  options.target = unwrapTarget(given.target) ?? document.body

  return options
}
