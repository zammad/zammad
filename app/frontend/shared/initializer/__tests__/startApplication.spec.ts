// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createPinia, setActivePinia } from 'pinia'

import { waitForNextTick } from '#tests/support/utils.ts'

import { initializeDefaultEntityAttributes } from '#shared/entities/core/attributes/composables/useEntityAttributes.ts'
import {
  mockApplicationConfigQuery,
  mockApplicationConfigQueryError,
} from '#shared/graphql/queries/applicationConfig.mocks.ts'
import { mockCurrentUserQuery } from '#shared/graphql/queries/currentUser.mocks.ts'
import { mockLocalesQuery } from '#shared/graphql/queries/locales.mocks.ts'
import { mockSessionQuery, mockSessionQueryError } from '#shared/graphql/queries/session.mocks.ts'
import { mockTranslationsQuery } from '#shared/graphql/queries/translations.mocks.ts'
import { EnumTextDirection } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'
import { useAuthenticationStore } from '#shared/stores/authentication.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'
import { useSessionStore } from '#shared/stores/session.ts'
import { GraphQLErrorTypes } from '#shared/types/error.ts'
import { createDeferred } from '#shared/utils/helpers.ts'

import { startApplication } from '../startApplication.ts'

vi.mock('#shared/entities/core/attributes/composables/useEntityAttributes.ts', () => ({
  initializeDefaultEntityAttributes: vi.fn(),
}))

const locales = [
  {
    locale: 'de-de',
    language: 'de',
    name: 'Deutsch',
    dir: EnumTextDirection.Ltr,
    alias: 'de',
    active: true,
  },
  {
    locale: 'en-us',
    language: 'en',
    name: 'English (United States)',
    dir: EnumTextDirection.Ltr,
    alias: 'en',
    active: true,
  },
]

describe('startApplication', () => {
  let requested: string[]
  let sessionAnswered: Promise<void>
  let localesAnswered: Promise<void>
  let translationsAnswered: Record<string, Promise<void>>
  let userLocale: string | null

  const setUserLocaleOfPage = (locale: string) => {
    const meta = document.createElement('meta')
    meta.name = 'user-locale'
    meta.content = locale
    document.head.append(meta)
  }

  const translationsRequests = () =>
    requested.filter((operation) => operation.startsWith('translations'))

  beforeEach(() => {
    setActivePinia(createPinia())
    localStorage.clear()

    requested = []
    sessionAnswered = Promise.resolve()
    localesAnswered = Promise.resolve()
    translationsAnswered = {}
    userLocale = 'de-de'

    mockSessionQuery(async () => {
      requested.push('session')
      await sessionAnswered

      return { session: { id: 'session-id', afterAuth: null } }
    })
    mockApplicationConfigQuery(() => {
      requested.push('applicationConfig')

      return { applicationConfig: [{ key: 'product_name', value: 'Zammad Test' }] }
    })
    mockLocalesQuery(async () => {
      requested.push('locales')
      await localesAnswered

      return { locales }
    })
    mockTranslationsQuery(async ({ locale }) => {
      requested.push(`translations:${locale}`)
      await translationsAnswered[locale]

      return {
        translations: {
          isCacheStillValid: false,
          cacheKey: 'key',
          translations: { Login: `Login (${locale})` },
        },
      }
    })
    mockCurrentUserQuery(() => {
      requested.push('currentUser')

      return { currentUser: { preferences: { locale: userLocale } } }
    })
  })

  afterEach(() => {
    document.querySelector('meta[name="user-locale"]')?.remove()
  })

  it('checks the session before every other request', async () => {
    setUserLocaleOfPage('de-de')

    const session = createDeferred<void>()
    sessionAnswered = session.promise

    const started = startApplication()

    await vi.waitFor(() => expect(requested).toContain('session'))
    await waitForNextTick()

    expect(requested).toEqual(['session'])

    session.resolve()
    await started
  })

  it('loads the configuration, the user and the translations of the user locale of the page together', async () => {
    setUserLocaleOfPage('de-de')

    const localesAnswer = createDeferred<void>()
    localesAnswered = localesAnswer.promise

    const started = startApplication()

    // The locales are not answered yet.
    await vi.waitFor(() =>
      expect(requested.toSorted()).toEqual([
        'applicationConfig',
        'currentUser',
        'locales',
        'session',
        'translations:de-de',
      ]),
    )

    localesAnswer.resolve()
    await started

    expect(translationsRequests()).toHaveLength(1)
    expect(useLocaleStore().localeData?.locale).toBe('de-de')
    expect(document.documentElement.getAttribute('lang')).toBe('de-de')
    expect(useSessionStore().initialized).toBe(true)
    expect(useAuthenticationStore().authenticated).toBe(true)
    expect(initializeDefaultEntityAttributes).toHaveBeenCalledOnce()
  })

  it('loads the translations of the browser language without a user locale in the page', async () => {
    userLocale = null

    await startApplication()

    expect(translationsRequests()).toEqual(['translations:en-us'])
    expect(useLocaleStore().localeData?.locale).toBe('en-us')
  })

  it.each(['en-us', 'de-de'])(
    'switches to the locale of the user when the page names another one, and %s is answered last',
    async (answeredLast) => {
      setUserLocaleOfPage('en-us')

      const answer = createDeferred<void>()
      translationsAnswered[answeredLast] = answer.promise

      const started = startApplication()

      await vi.waitFor(() => expect(requested).toContain('translations:de-de'))
      answer.resolve()
      await started

      expect(useLocaleStore().localeData?.locale).toBe('de-de')
      expect(document.documentElement.getAttribute('lang')).toBe('de-de')
      expect(i18n.t('Login')).toBe('Login (de-de)')
    },
  )

  it('loads neither the user nor the user locale of the page without a session', async () => {
    setUserLocaleOfPage('de-de')
    mockSessionQueryError('Authentication required', { type: GraphQLErrorTypes.NotAuthorized })

    const authentication = useAuthenticationStore()
    authentication.authenticated = true

    await startApplication()

    expect(requested).not.toContain('currentUser')
    expect(translationsRequests()).toEqual(['translations:en-us'])
    expect(authentication.authenticated).toBe(false)
    expect(useSessionStore().initialized).toBe(false)
    expect(initializeDefaultEntityAttributes).not.toHaveBeenCalled()
  })

  it('rejects when the configuration cannot be loaded', async () => {
    mockApplicationConfigQueryError('Config unavailable', { type: GraphQLErrorTypes.UnknownError })

    await expect(startApplication()).rejects.toThrow('Config unavailable')
  })
})
