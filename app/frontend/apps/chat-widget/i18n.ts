// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

export type Translations = Record<string, string>

declare global {
  interface Window {
    ZammadChatTranslations?: Record<string, Translations>
  }
}

// Marks a string for the translation catalog.
export const __ = (source: string) => source

// The language of the page, in the spelling of the catalog; without one of its own, the catalog of
// the language without its region.
export const resolveLanguage = (
  given: string | undefined,
  available: readonly string[],
): string | undefined => {
  const language = (given || document.documentElement.getAttribute('lang') || '').toLowerCase()

  if (!language) return undefined
  if (available.includes(language)) return language

  return language.replace(/-.+$/, '')
}

// The catalogs are scripts: Zammad sends its static files without CORS headers, so the script of
// another website cannot fetch them.
export const loadTranslations = (language: string, catalog: string): Promise<Translations> =>
  new Promise((resolve) => {
    const script = document.createElement('script')

    const done = () => {
      script.remove()
      resolve(window.ZammadChatTranslations?.[language] ?? {})
    }

    script.src = catalog
    script.onload = done
    script.onerror = done

    document.head.appendChild(script)
  })

export const translate = (translations: Translations, source: string, ...items: string[]) =>
  items.reduce((text, item) => text.replace(/%s/, item), translations[source] || source)
