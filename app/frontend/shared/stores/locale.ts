// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { defineStore } from 'pinia'
import { effectScope, ref } from 'vue'

import { useLocalesLazyQuery } from '#shared/graphql/queries/locales.api.ts'
import type { LocalesQuery, LocalesQueryVariables } from '#shared/graphql/types.ts'
import localeForBrowserLanguage from '#shared/i18n/localeForBrowserLanguage.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import log from '#shared/utils/log.ts'

import { useTranslationsStore } from './translations.ts'

import type { LastArrayElement } from 'type-fest'

type Locale = LastArrayElement<LocalesQuery['locales']>

let localesQuery: QueryHandler<LocalesQuery, LocalesQueryVariables>

const getLocalesQuery = () => {
  if (localesQuery) return localesQuery

  const scope = effectScope()
  scope.run(() => {
    localesQuery = new QueryHandler(
      useLocalesLazyQuery({
        variables: { onlyActive: true },
        context: { batch: { active: false } },
      }),
    )
  })

  return localesQuery
}

export const useLocaleStore = defineStore(
  'locale',
  () => {
    const localeData = ref<Maybe<Locale>>(null)
    const locales = ref<Maybe<LocalesQuery['locales']>>(null)

    const translations = useTranslationsStore()

    let loadingLocales: Promise<void> | undefined
    let latestRequest: { locale?: string; done: Promise<void> } | undefined

    const loadLocales = (): Promise<void> => {
      if (locales.value) return Promise.resolve()

      // Callers at the same time share one request: a second one would cancel the first.
      loadingLocales ||= getLocalesQuery()
        .query()
        .then(({ data: result }) => {
          locales.value = result?.locales || null
        })
        .finally(() => {
          loadingLocales = undefined
        })

      return loadingLocales
    }

    const applyLocale = (newLocaleData: NonNullable<Locale>) => {
      localeData.value = newLocaleData

      document.documentElement.setAttribute('dir', newLocaleData.dir)
      document.documentElement.setAttribute('lang', newLocaleData.locale)
    }

    const findLocale = (locale?: string) => locales.value?.find((elem) => elem.locale === locale)

    // Only the locale requested last is applied: callers of the same locale join its request,
    //   and an older request waits for the newer one instead.
    const request = (
      locale: string | undefined,
      set: (isLatest: () => boolean) => Promise<void>,
    ): Promise<void> => {
      if (locale && latestRequest?.locale === locale) return latestRequest.done

      const current = { locale, done: Promise.resolve() }
      const isLatest = () => latestRequest === current

      latestRequest = current

      current.done = set(isLatest)
        .then(() => {
          if (!isLatest()) return latestRequest?.done
        })
        .finally(() => {
          if (isLatest()) latestRequest = undefined
        })

      return current.done
    }

    const setLocale = (locale?: string): Promise<void> =>
      request(locale, async (isLatest) => {
        await loadLocales()

        if (!isLatest()) return

        const newLocaleData = findLocale(locale) || localeForBrowserLanguage(locales.value || [])

        log.debug('localeStore.setLocale()', newLocaleData)

        if (localeData.value?.locale === newLocaleData.locale) return

        const applyTranslations = await translations.fetch(newLocaleData.locale)

        if (!isLatest()) return

        applyTranslations()
        applyLocale(newLocaleData)
      })

    // For a locale that is known to exist, like the one the page names at the start:
    //   its translations do not have to wait for the list of locales.
    const setKnownLocale = (locale: string): Promise<void> =>
      request(locale, async (isLatest) => {
        const [applyTranslations] = await Promise.all([translations.fetch(locale), loadLocales()])

        if (!isLatest()) return

        const newLocaleData = findLocale(locale)

        if (!newLocaleData) return setLocale()

        applyTranslations()
        applyLocale(newLocaleData)
      })

    return {
      locales,
      localeData,
      setLocale,
      setKnownLocale,
      loadLocales,
    }
  },
  {
    requiresAuth: false,
  },
)
