// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

// Names of its own: a chat that the old widget started is held by its websocket connection, and
// this widget could not go on with it on a website that changed its snippet.
const TOKEN = 'zammadChatSessionToken'
const UNSENT = 'zammadChatUnsentMessage'

const read = (name: string) => {
  try {
    return window.sessionStorage.getItem(name) ?? undefined
  } catch {
    return undefined
  }
}

const write = (name: string, value: string | undefined) => {
  try {
    if (value === undefined) {
      window.sessionStorage.removeItem(name)
    } else {
      window.sessionStorage.setItem(name, value)
    }
  } catch {
    // A full or blocked storage costs the chat its survival of a reload, nothing else.
  }
}

export const storedToken = () => read(TOKEN)
export const storeToken = (token: string) => write(TOKEN, token)

export const storedUnsentMessage = () => read(UNSENT)
export const storeUnsentMessage = (message: string | undefined) => write(UNSENT, message)

export const forgetChat = () => {
  write(TOKEN, undefined)
  write(UNSENT, undefined)
}
