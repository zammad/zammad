// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { provideApolloClient } from '@vue/apollo-composable'
import { createMockClient } from 'mock-apollo-client'
import { createPinia, setActivePinia } from 'pinia'

import { LocalesDocument } from '#shared/graphql/queries/locales.api.ts'
import { TranslationsDocument } from '#shared/graphql/queries/translations.api.ts'
import type { LocalesQuery } from '#shared/graphql/types.ts'
import { EnumTextDirection } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { i18n } from '#shared/i18n.ts'
import { createDeferred } from '#shared/utils/helpers.ts'

import { useLocaleStore } from '../locale.ts'

const mockQueryResult = (): LocalesQuery => {
  return {
    locales: [
      {
        __typename: 'Locale',
        id: convertToGraphQLId('Locale', 1),
        locale: 'de-de',
        language: 'de',
        name: 'Deutsch',
        dir: EnumTextDirection.Ltr,
        alias: 'de',
        active: true,
      },
      {
        __typename: 'Locale',
        id: convertToGraphQLId('Locale', 2),
        locale: 'ar',
        language: 'ar',
        name: 'Arabic',
        dir: EnumTextDirection.Rtl,
        alias: null,
        active: true,
      },
    ],
  }
}

// A plain variable: the singleton query fires its one request in whichever
// test loads the locales first, and `clearMocks` would wipe a spy before the
// asserting example runs.
let seenLocalesVariables: Record<string, unknown> | undefined
let localesRequests = 0
let translationsRequests = 0

// The translations of a locale listed here are answered when its promise settles.
let heldTranslations: Record<string, Promise<void>> = {}

const mockClient = (options?: Parameters<typeof createMockClient>[0]) => {
  const mockApolloClient = createMockClient(options)

  mockApolloClient.setRequestHandler(LocalesDocument, (variables) => {
    seenLocalesVariables = variables
    localesRequests += 1
    return Promise.resolve({ data: mockQueryResult() })
  })
  mockApolloClient.setRequestHandler(TranslationsDocument, async ({ locale }) => {
    translationsRequests += 1
    await heldTranslations[locale]
    return Promise.resolve({
      data: {
        translations: {
          isCacheStillValid: false,
          cacheKey: 'MOCKED_CACHE_KEY',
          translations: { Login: `Login (${locale})` },
        },
      },
    })
  })
  provideApolloClient(mockApolloClient)
}

describe('Translations Store', () => {
  setActivePinia(createPinia())
  mockClient()
  const locale = useLocaleStore()

  it('is empty by default', () => {
    expect(locale.localeData).toBe(null)
  })

  // The compat composable silently dropped the lazy query's default variables;
  // the native one must send the store's intent.
  it('requests only the active locales', async () => {
    await locale.loadLocales()

    expect(seenLocalesVariables).toEqual({ onlyActive: true })
  })

  it('sets rtl correctly', async () => {
    expect.assertions(4)
    await locale.setLocale('ar')
    expect(document.documentElement.getAttribute('dir')).toBe('rtl')
    expect(document.documentElement.getAttribute('lang')).toBe('ar')
    await locale.setLocale('de-de')
    expect(document.documentElement.getAttribute('dir')).toBe('ltr')
    expect(document.documentElement.getAttribute('lang')).toBe('de-de')
  })

  describe('with callers at the same time', () => {
    beforeEach(() => {
      // A new client, so that no answer comes from the cache. It does not merge equal
      //   queries that run at the same time, so that every started query counts.
      mockClient({ queryDeduplication: false })
      setActivePinia(createPinia())
      localesRequests = 0
      translationsRequests = 0
      heldTranslations = {}
    })

    it('loads the locales once', async () => {
      const store = useLocaleStore()

      await Promise.all([store.loadLocales(), store.loadLocales()])

      expect(localesRequests).toBe(1)
      expect(store.locales).toHaveLength(2)
    })

    it('loads the translations once for the same locale', async () => {
      const store = useLocaleStore()

      await Promise.all([store.setLocale('ar'), store.setLocale('ar')])

      expect(localesRequests).toBe(1)
      expect(translationsRequests).toBe(1)
      expect(store.localeData?.locale).toBe('ar')
    })

    it('loads the translations once when a known locale is set as well', async () => {
      const store = useLocaleStore()

      await Promise.all([store.setKnownLocale('ar'), store.setLocale('ar')])

      expect(localesRequests).toBe(1)
      expect(translationsRequests).toBe(1)
      expect(store.localeData?.locale).toBe('ar')
      expect(document.documentElement.getAttribute('dir')).toBe('rtl')
    })

    it('loads the translations once when a known locale is set twice', async () => {
      const store = useLocaleStore()

      await Promise.all([store.setKnownLocale('ar'), store.setKnownLocale('ar')])

      expect(translationsRequests).toBe(1)
      expect(store.localeData?.locale).toBe('ar')
    })

    it('lets every caller wait until the locale is set', async () => {
      const store = useLocaleStore()

      store.setLocale('ar')
      await store.setLocale('ar')

      expect(store.localeData?.locale).toBe('ar')
    })

    it('keeps the locale that was requested last when an earlier one is answered later', async () => {
      const store = useLocaleStore()

      const answerFirst = createDeferred<void>()
      heldTranslations.ar = answerFirst.promise

      const first = store.setKnownLocale('ar')
      await store.setLocale('de-de')

      answerFirst.resolve()
      await first

      expect(store.localeData?.locale).toBe('de-de')
      expect(document.documentElement.getAttribute('dir')).toBe('ltr')
      expect(i18n.t('Login')).toBe('Login (de-de)')
    })

    it('keeps the active locale when it is requested again while another one is loading', async () => {
      const store = useLocaleStore()
      await store.setLocale('de-de')

      const answerOther = createDeferred<void>()
      heldTranslations.ar = answerOther.promise

      const other = store.setKnownLocale('ar')
      await store.setLocale('de-de')

      answerOther.resolve()
      await other

      expect(store.localeData?.locale).toBe('de-de')
      expect(i18n.t('Login')).toBe('Login (de-de)')
    })

    it('applies a locale that is requested while an earlier request waits for the locales', async () => {
      const store = useLocaleStore()

      await Promise.all([store.setLocale('de-de'), store.setKnownLocale('ar')])

      expect(translationsRequests).toBe(1)
      expect(store.localeData?.locale).toBe('ar')
      expect(i18n.t('Login')).toBe('Login (ar)')
    })

    it('lets an earlier caller wait until the locale requested last is set', async () => {
      const store = useLocaleStore()

      const first = store.setLocale('ar')
      store.setLocale('de-de')
      await first

      expect(store.localeData?.locale).toBe('de-de')
    })

    it('uses the browser language for a known locale that is not in the list', async () => {
      const store = useLocaleStore()

      await store.setKnownLocale('xx-yy')

      expect(store.localeData?.locale).toBe('en-us')
    })
  })
})
