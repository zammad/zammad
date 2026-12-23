// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed } from 'vue'

import { QueryHandler, SubscriptionHandler } from '#shared/server/apollo/handler/index.ts'

import { useSettingsQuery } from '#desktop/pages/admin/graphql/queries/settings.api.ts'
import { useSettingUpdatesSubscription } from '#desktop/pages/admin/graphql/subscriptions/settingUpdates.api.ts'

// Requests of their own, so the batch with other queries of the app holds back neither of them.
const unbatched = { batch: { active: false } }

/**
 * All settings are loaded once and kept current by the subscription, so every settings page after
 *   the first one opens without waiting. On a direct opening, the page's own area comes first.
 */
export const useAdminSettings = (area: string) => {
  const allSettingsQuery = new QueryHandler(useSettingsQuery({ context: unbatched }))
  const allSettings = allSettingsQuery.result()

  const areaSettingsQuery = new QueryHandler(
    useSettingsQuery({
      variables: { area },
      enabled: () => !allSettings.value,
      context: unbatched,
    }),
  )
  const areaSettings = areaSettingsQuery.result()

  // A changed setting is written to the normalized cache by its id, and both lists show it.
  new SubscriptionHandler(useSettingUpdatesSubscription())

  const settings = computed(() => {
    if (allSettings.value)
      return allSettings.value.settings.filter((setting) => setting.area === area)

    return areaSettings.value?.settings || []
  })

  const allSettingsError = allSettingsQuery.operationError()
  const areaSettingsError = areaSettingsQuery.operationError()

  const hasSettings = computed(() => Boolean(allSettings.value || areaSettings.value))

  // Either request is enough; the page fails only when both did.
  const error = computed(() =>
    !hasSettings.value && allSettingsError.value && areaSettingsError.value
      ? __('Loading failed, please try again later.')
      : null,
  )

  const loading = computed(() => !hasSettings.value && !error.value)

  return { settings, loading, error }
}
