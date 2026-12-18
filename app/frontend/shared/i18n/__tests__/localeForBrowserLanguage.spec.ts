// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { EnumTextDirection } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import localeForBrowserLanguage from '../localeForBrowserLanguage.ts'

describe('localeFinder', () => {
  let windowSpy: any

  beforeEach(() => {
    windowSpy = vi.spyOn(window.navigator, 'languages', 'get')
  })

  afterEach(() => {
    windowSpy.mockRestore()
  })

  const locales = [
    {
      __typename: 'Locale' as const,
      id: convertToGraphQLId('Locale', 1),
      active: true,
      alias: 'de',
      dir: EnumTextDirection.Ltr,
      locale: 'de-de',
      name: 'Deutsch',
      language: 'de',
    },
    {
      __typename: 'Locale' as const,
      id: convertToGraphQLId('Locale', 2),
      active: true,
      alias: 'es',
      dir: EnumTextDirection.Ltr,
      locale: 'es-es',
      name: 'Español',
      language: 'es',
    },
    {
      __typename: 'Locale' as const,
      id: convertToGraphQLId('Locale', 3),
      active: true,
      alias: '',
      dir: EnumTextDirection.Ltr,
      locale: 'es-co',
      name: 'Español (Colombia)',
      language: 'es',
    },
  ]

  it('returns correct locale for direct match', () => {
    windowSpy.mockImplementation(() => ['es-CO'])
    expect(localeForBrowserLanguage(locales)).toStrictEqual(locales[2])
  })

  it('returns correct locale for alias match', () => {
    windowSpy.mockImplementation(() => ['es-MX'])
    expect(localeForBrowserLanguage(locales)).toStrictEqual(locales[1])
  })

  it('returns default locale for no match', () => {
    windowSpy.mockImplementation(() => ['sv-SV'])
    expect(localeForBrowserLanguage(locales)).toStrictEqual({
      __typename: 'Locale',
      active: true,
      alias: 'en',
      dir: EnumTextDirection.Ltr,
      locale: 'en-us',
      name: 'English (United States)',
      language: 'en',
    })
  })
})
