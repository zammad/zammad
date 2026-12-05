// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { provideApolloClient } from '@vue/apollo-composable'
import { createMockClient } from 'mock-apollo-client'
import { createPinia, setActivePinia } from 'pinia'

import { TranslationsDocument } from '#shared/graphql/queries/translations.api.ts'
import type { TranslationsPayload } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'

import { LOCAL_STORAGE_KEY, useTranslationsStore } from '../translations.ts'

const mockQueryResult = (locale: string, cacheKey: string | null): TranslationsPayload => {
  if (cacheKey === 'MOCKED_CACHE_KEY')
    return {
      isCacheStillValid: true,
      cacheKey,
      translations: {},
    }

  if (locale === 'de-de')
    return {
      isCacheStillValid: false,
      cacheKey: 'MOCKED_CACHE_KEY',
      translations: {
        Login: 'Anmeldung',
      },
    }

  return {
    isCacheStillValid: false,
    cacheKey: 'MOCKED_CACHE_KEY',
    translations: {
      Login: 'Login (translated)',
    },
  }
}

let lastQueryResult: TranslationsPayload

const mockClient = () => {
  const mockApolloClient = createMockClient()

  mockApolloClient.setRequestHandler(TranslationsDocument, (variables) => {
    lastQueryResult = mockQueryResult(variables.locale, variables.cacheKey)

    return Promise.resolve({ data: { translations: lastQueryResult } })
  })

  provideApolloClient(mockApolloClient)
}

describe('Translations Store', () => {
  setActivePinia(createPinia())
  const translations = useTranslationsStore()
  mockClient()

  const load = async (locale: string) => (await translations.fetch(locale))()

  beforeEach(() => {
    localStorage.clear()
  })

  it('is empty by default', () => {
    expect(translations.cacheKey).toBe('CACHE_EMPTY')
    expect(translations.translationData).toStrictEqual({})
    expect(i18n.t('Login')).toBe('Login')
  })

  it('loads translations without cache', async () => {
    await load('de-de')

    expect(lastQueryResult.isCacheStillValid).toBe(false)
    expect(translations.cacheKey.length).toBeGreaterThan(5)
    expect(translations.translationData).toHaveProperty('Login', 'Anmeldung')
    expect(i18n.t('Login')).toBe('Anmeldung')
  })

  it('switch to en-us translations', async () => {
    await load('en-us')

    expect(lastQueryResult.isCacheStillValid).toBe(false)
    expect(translations.cacheKey.length).toBeGreaterThan(5)
    expect(translations.translationData).toHaveProperty('Login', 'Login (translated)')
  })

  it('applies the fetched translations only when asked to', async () => {
    await load('en-us')
    localStorage.clear()

    const applyTranslations = await translations.fetch('de-de')

    expect(i18n.t('Login')).toBe('Login (translated)')
    expect(localStorage.getItem(LOCAL_STORAGE_KEY)).toBeNull()

    applyTranslations()

    expect(i18n.t('Login')).toBe('Anmeldung')
  })

  it('loads translations from a warm cache', async () => {
    localStorage.setItem(
      LOCAL_STORAGE_KEY,
      JSON.stringify({
        cacheKey: 'MOCKED_CACHE_KEY',
        translations: {
          Login: 'Anmeldung',
        },
        locale: 'de-de',
      }),
    )

    await load('de-de')

    expect(lastQueryResult.isCacheStillValid).toBe(true)
    expect(lastQueryResult.translations).toStrictEqual({})
    expect(translations.cacheKey.length).toBeGreaterThan(5)
    expect(translations.translationData).toHaveProperty('Login', 'Anmeldung')
    expect(i18n.t('Login')).toBe('Anmeldung')
  })
})
