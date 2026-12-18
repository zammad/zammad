// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { zammadAddress } from '../address.ts'

describe('zammadAddress', () => {
  const script = 'https://zammad.example.com/chat/widget.js'

  it('is where the script came from', () => {
    expect(zammadAddress('', script)).toBe('https://zammad.example.com')
  })

  it('keeps the port of the script', () => {
    expect(zammadAddress('', 'http://localhost:3000/chat/widget.js')).toBe('http://localhost:3000')
  })

  it.each([
    ['wss://support.example.org/ws', 'https://support.example.org'],
    ['ws://support.example.org/ws', 'http://support.example.org'],
    ['wss://support.example.org', 'https://support.example.org'],
    ['wss://support.example.org/zammad/ws', 'https://support.example.org/zammad'],
    ['https://support.example.org', 'https://support.example.org'],
  ])('is derived from the host option %s when that names another machine', (host, address) => {
    expect(zammadAddress(host, script)).toBe(address)
  })

  // The port of the old websocket server does not serve the new widget.
  it('goes by the script when the host option names the same machine', () => {
    expect(zammadAddress('wss://zammad.example.com:6042', script)).toBe(
      'https://zammad.example.com',
    )
  })

  it('goes by the host option for a script without an address', () => {
    expect(zammadAddress('wss://support.example.org/ws', undefined)).toBe(
      'https://support.example.org',
    )
  })

  it('is unknown without both, or with a host option that is no address', () => {
    expect(zammadAddress('', undefined)).toBeUndefined()
    expect(zammadAddress('nonsense', undefined)).toBeUndefined()
  })
})
