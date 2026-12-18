// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

// The longest delay a browser takes, longer ones would fire at once.
const MAX_DELAY = 2 ** 31 - 1

export class Timeout {
  private id?: ReturnType<typeof setTimeout>

  constructor(
    private readonly minutes: number,
    private readonly callback: () => void,
  ) {}

  start() {
    this.stop()

    const delay = this.minutes * 60_000

    // A website may give Infinity for "never".
    if (!Number.isFinite(delay)) return

    this.id = setTimeout(this.callback, Math.min(delay, MAX_DELAY))
  }

  stop() {
    clearTimeout(this.id)
    this.id = undefined
  }
}
