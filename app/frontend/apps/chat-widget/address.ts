// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

const origin = (address: string | undefined) => {
  if (!address) return undefined

  try {
    return new URL(address)
  } catch {
    return undefined
  }
}

// The old widget took the address of the websocket server as `host`, e.g. wss://zammad.example.com/ws.
const fromHostOption = (host: string) => {
  const url = origin(host.replace(/^ws(s?):/i, 'http$1:'))

  if (!url) return undefined

  url.pathname = url.pathname.replace(/\/ws\/?$/i, '')

  return url
}

const withoutTrailingSlash = (url: URL) => `${url.origin}${url.pathname}`.replace(/\/+$/, '')

// Where Zammad is: named by `host`, otherwise where the script came from. A `host` on the machine
// the script came from can carry the port of the old websocket server, so the script wins there.
export const zammadAddress = (host: string, scriptAddress: string | undefined) => {
  const fromScript = origin(scriptAddress)
  const fromHost = fromHostOption(host)

  if (fromHost && (!fromScript || fromHost.hostname !== fromScript.hostname)) {
    return withoutTrailingSlash(fromHost)
  }

  return fromScript?.origin
}
