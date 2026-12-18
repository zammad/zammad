// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import {
  forgetChat,
  storedToken,
  storedUnsentMessage,
  storeToken,
  storeUnsentMessage,
} from '../storage.ts'

describe('storage of the chat', () => {
  afterEach(() => {
    window.sessionStorage.clear()
  })

  it('keeps the token and the unsent message for the pages of this tab', () => {
    storeToken('visitor-token')
    storeUnsentMessage('Hello <b>there</b>')

    expect(storedToken()).toBe('visitor-token')
    expect(storedUnsentMessage()).toBe('Hello <b>there</b>')
  })

  it('leaves the names of the old widget alone', () => {
    storeToken('visitor-token')
    storeUnsentMessage('Hello')

    expect(window.sessionStorage.getItem('sessionId')).toBeNull()
    expect(window.sessionStorage.getItem('unfinished_message')).toBeNull()
  })

  it('forgets the unsent message and keeps the token', () => {
    storeToken('visitor-token')
    storeUnsentMessage('Hello')

    storeUnsentMessage(undefined)

    expect(storedToken()).toBe('visitor-token')
    expect(storedUnsentMessage()).toBeUndefined()
  })

  it('forgets the chat', () => {
    storeToken('visitor-token')
    storeUnsentMessage('Hello')

    forgetChat()

    expect(storedToken()).toBeUndefined()
    expect(storedUnsentMessage()).toBeUndefined()
    expect(window.sessionStorage).toHaveLength(0)
  })

  it('goes on without a storage that refuses to be written or read', () => {
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('The quota has been exceeded.', 'QuotaExceededError')
    })
    const getItem = vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new DOMException('The operation is insecure.', 'SecurityError')
    })

    expect(() => storeToken('visitor-token')).not.toThrow()
    expect(storedToken()).toBeUndefined()

    setItem.mockRestore()
    getItem.mockRestore()
  })
})
