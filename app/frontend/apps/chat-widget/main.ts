// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { ZammadChat } from './ZammadChat.ts'

declare global {
  interface Window {
    ZammadChat: new (options?: Record<string, unknown>) => ZammadChat
  }
}

// Set by the build of the widget (vite.config.chat-widget.mjs).
declare const ZAMMAD_CHAT_LOCALES: readonly string[]
declare const ZAMMAD_CHAT_DIGEST: string

// Only known while the script is evaluated, and it is where Zammad is.
const scriptAddress = (document.currentScript as HTMLScriptElement | null)?.src

window.ZammadChat = class extends ZammadChat {
  constructor(options?: Record<string, unknown>) {
    super(options, {
      scriptAddress,
      locales: ZAMMAD_CHAT_LOCALES,
      digest: ZAMMAD_CHAT_DIGEST,
      reload: () => window.location.reload(),
    })
  }
}
