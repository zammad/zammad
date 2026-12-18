// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { loadTranslations, resolveLanguage, translate } from '../i18n.ts'

describe('resolveLanguage', () => {
  const available = ['de', 'pt-br', 'zh-cn']

  afterEach(() => {
    document.documentElement.removeAttribute('lang')
  })

  it('takes the language given', () => {
    document.documentElement.setAttribute('lang', 'fr')

    expect(resolveLanguage('de', available)).toBe('de')
  })

  it('falls back to the language of the page', () => {
    document.documentElement.setAttribute('lang', 'de')

    expect(resolveLanguage(undefined, available)).toBe('de')
  })

  it('falls back to the language without its region', () => {
    document.documentElement.setAttribute('lang', 'de-AT')

    expect(resolveLanguage(undefined, available)).toBe('de')
  })

  it('keeps the region where it has a catalog of its own, however it is spelled', () => {
    expect(resolveLanguage('pt-BR', available)).toBe('pt-br')
  })

  it('is none for a page without a language', () => {
    expect(resolveLanguage(undefined, available)).toBeUndefined()
  })
})

describe('loadTranslations', () => {
  const catalogScript = () =>
    document.head.querySelector<HTMLScriptElement>('script[src*="/assets/chat/widget/locales/"]')

  afterEach(() => {
    delete window.ZammadChatTranslations
  })

  const catalog = 'https://zammad.example.com/assets/chat/widget/locales/de-03680b43.js'

  it('loads the catalog of the language as a script', async () => {
    const translations = loadTranslations('de', catalog)
    const script = catalogScript() as HTMLScriptElement

    expect(script.src).toBe(catalog)

    window.ZammadChatTranslations = { de: { Send: 'Senden' } }
    script.onload?.(new Event('load'))

    await expect(translations).resolves.toEqual({ Send: 'Senden' })
    expect(catalogScript()).toBeNull()
  })

  it('goes on without translations when the catalog cannot be loaded', async () => {
    const translations = loadTranslations('de', catalog)

    catalogScript()?.onerror?.(new Event('error'))

    await expect(translations).resolves.toEqual({})
  })
})

describe('translate', () => {
  it('returns the translation', () => {
    expect(translate({ Send: 'Senden' }, 'Send')).toBe('Senden')
  })

  it('returns the source without a translation, or with an empty one', () => {
    expect(translate({ Connecting: '' }, 'Connecting')).toBe('Connecting')
    expect(translate({}, 'Send')).toBe('Send')
  })

  it('fills in the placeholders one after the other', () => {
    expect(translate({ '%s of %s': '%s von %s' }, '%s of %s', '1', '2')).toBe('1 von 2')
  })
})
