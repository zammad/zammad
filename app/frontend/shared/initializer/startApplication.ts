// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { initializeDefaultEntityAttributes } from '#shared/entities/core/attributes/composables/useEntityAttributes.ts'
import { useApplicationStore } from '#shared/stores/application.ts'
import { useAuthenticationStore } from '#shared/stores/authentication.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'
import { useSessionStore } from '#shared/stores/session.ts'

// The page names the locale of the signed-in user, so that the translations
//   do not have to wait for the current user.
const userLocaleOfPage = () =>
  document.querySelector<HTMLMetaElement>('meta[name="user-locale"]')?.content

/**
 * Loads what the application needs before it can be mounted: the session, and then at the
 *   same time the configuration, the user and the locale with its translations.
 */
export const startApplication = async (): Promise<void> => {
  const session = useSessionStore()
  const authentication = useAuthenticationStore()
  const locale = useLocaleStore()

  // The session check stays the first request: the server expects the browser
  //   fingerprint it carries before any other request of a session.
  const sessionId = await session.checkSession()

  // Clears the flag kept in the storage when the session is no longer valid.
  authentication.authenticated = Boolean(sessionId)

  const userLocale = sessionId ? userLocaleOfPage() : undefined

  const loading: Promise<unknown>[] = [
    useApplicationStore().getConfig(),
    userLocale ? locale.setKnownLocale(userLocale) : locale.setLocale(),
  ]

  if (sessionId) {
    loading.push(session.getCurrentUser())

    // Pre-warm the default entity attribute queries in parallel with the
    // current-user and config requests, so the cache is hot by the time the
    // first form mounts and asks for them.
    initializeDefaultEntityAttributes()
  }

  await Promise.all(loading)

  if (sessionId) session.initialized = true
}
