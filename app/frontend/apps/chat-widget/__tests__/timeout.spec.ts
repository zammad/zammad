// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { Timeout } from '../timeout.ts'

describe('Timeout', () => {
  beforeEach(() => {
    vi.useFakeTimers()
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('calls back after the minutes given', () => {
    const callback = vi.fn()

    new Timeout(2, callback).start()

    vi.advanceTimersByTime(119_000)

    expect(callback).not.toHaveBeenCalled()

    vi.advanceTimersByTime(1_000)

    expect(callback).toHaveBeenCalledOnce()
  })

  it('starts anew when it is started again', () => {
    const callback = vi.fn()
    const timeout = new Timeout(2, callback)

    timeout.start()
    vi.advanceTimersByTime(60_000)
    timeout.start()
    vi.advanceTimersByTime(119_000)

    expect(callback).not.toHaveBeenCalled()

    vi.advanceTimersByTime(1_000)

    expect(callback).toHaveBeenCalledOnce()
  })

  it('does not call back once it was stopped', () => {
    const callback = vi.fn()
    const timeout = new Timeout(2, callback)

    timeout.start()
    timeout.stop()
    vi.advanceTimersByTime(600_000)

    expect(callback).not.toHaveBeenCalled()
  })

  // Browsers take a delay of 32 bits, a longer one would fire at once.
  it.each([35_792, 99_999, Infinity])('does not call back early for %s minutes', (minutes) => {
    const callback = vi.fn()

    new Timeout(minutes, callback).start()

    vi.advanceTimersByTime(24 * 60 * 60_000)

    expect(callback).not.toHaveBeenCalled()
  })
})
