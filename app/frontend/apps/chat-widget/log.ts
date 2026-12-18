// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

export class Log {
  constructor(private readonly enabled: boolean) {}

  debug(...items: unknown[]) {
    if (this.enabled) console.log('chat:', ...items)
  }

  error(...items: unknown[]) {
    console.error('chat:', ...items)
  }
}
