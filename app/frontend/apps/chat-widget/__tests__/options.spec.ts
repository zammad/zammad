// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { resolveOptions } from '../options.ts'

describe('resolveOptions', () => {
  it('starts from the defaults of the old widget', () => {
    expect(resolveOptions()).toMatchObject({
      chatId: undefined,
      show: true,
      target: document.body,
      host: '',
      debug: false,
      flat: false,
      cssAutoload: true,
      buttonClass: 'open-zammad-chat',
      inactiveClass: 'is-inactive',
      title: '<strong>Chat</strong> with us!',
      scrollHint: 'Scroll down to see new messages',
      idleTimeout: 6,
      inactiveTimeout: 8,
      waitingListTimeout: 4,
    })
  })

  it('takes every option that is kept or adapted', () => {
    const callback = vi.fn()
    const target = document.createElement('div')

    const given = {
      chatId: 3,
      show: false,
      target,
      host: 'wss://zammad.example.com/ws',
      debug: true,
      flat: true,
      lang: 'de',
      cssAutoload: false,
      cssUrl: 'https://website.example.com/chat.css',
      fontSize: '12px',
      background: '#494d52',
      buttonClass: 'open-chat',
      inactiveClass: 'off',
      title: 'Talk to us',
      scrollHint: 'More below',
      idleTimeout: 1,
      inactiveTimeout: 2,
      waitingListTimeout: 3,
      onReady: callback,
      onCloseAnimationEnd: callback,
      onError: callback,
      onOpenAnimationEnd: callback,
      onConnectionReestablished: callback,
      onSessionClosed: callback,
      onConnectionEstablished: callback,
      onCssLoaded: callback,
    }

    expect(resolveOptions(given)).toEqual(given)
  })

  it('ignores the options that were dropped and those it never knew', () => {
    const options = resolveOptions({
      chatId: 1,
      idleTimeoutIntervallCheck: 0.5,
      inactiveTimeoutIntervallCheck: 0.5,
      waitingListTimeoutIntervallCheck: 0.5,
      somethingElse: true,
    })

    expect(options).not.toHaveProperty('idleTimeoutIntervallCheck')
    expect(options).not.toHaveProperty('inactiveTimeoutIntervallCheck')
    expect(options).not.toHaveProperty('waitingListTimeoutIntervallCheck')
    expect(options).not.toHaveProperty('somethingElse')
  })

  it('keeps the default of an option given without a value', () => {
    expect(resolveOptions({ title: undefined, buttonClass: null })).toMatchObject({
      title: '<strong>Chat</strong> with us!',
      buttonClass: 'open-zammad-chat',
    })
  })

  it('unwraps a jQuery object given as target, as snippets for the old widget do', () => {
    const target = document.createElement('div')

    expect(resolveOptions({ target: { get: (index: number) => [target][index] } }).target).toBe(
      target,
    )
  })

  it('falls back to the body for a target that is no element', () => {
    expect(resolveOptions({ target: 'body' }).target).toBe(document.body)
  })
})
