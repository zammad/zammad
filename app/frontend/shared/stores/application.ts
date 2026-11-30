// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { defineStore } from 'pinia'
import { computed, effectScope, ref } from 'vue'

import { useNotifications } from '#shared/components/CommonNotifications/index.ts'
import { useApplicationLoaded } from '#shared/composables/useApplicationLoaded.ts'
import { useApplicationConfigQuery } from '#shared/graphql/queries/applicationConfig.api.ts'
import { useConfigUpdatesSubscription } from '#shared/graphql/subscriptions/configUpdates.api.ts'
import type {
  ApplicationConfigQuery,
  ApplicationConfigQueryVariables,
} from '#shared/graphql/types.ts'
import { QueryHandler, SubscriptionHandler } from '#shared/server/apollo/handler/index.ts'
import type { ConfigList } from '#shared/types/store.ts'
import testFlags from '#shared/utils/testFlags.ts'

let configUpdatesSubscriptionInitialized = false

let applicationConfigQuery: QueryHandler<ApplicationConfigQuery, ApplicationConfigQueryVariables>

const getApplicationConfigQuery = () => {
  if (applicationConfigQuery) return applicationConfigQuery

  const scope = effectScope()
  scope.run(() => {
    applicationConfigQuery = new QueryHandler(
      useApplicationConfigQuery({
        fetchPolicy: 'no-cache',
        context: { batch: { active: false } },
      }),
    )
  })

  return applicationConfigQuery
}

// TODO: consider switching from notification to a modal dialog, and improving the message
const notifications = useNotifications()
const { loaded } = useApplicationLoaded()

export const useApplicationStore = defineStore(
  'application',
  () => {
    const loading = computed(() => !loaded.value)
    const initialized = ref(false)

    const setLoaded = (): void => {
      if (notifications.hasErrors()) {
        const loadingAppElement: Maybe<HTMLElement> = document.getElementById('loading-app')

        loadingAppElement
          ?.getElementsByClassName('loading-animation')
          .item(0)
          ?.classList.add('error')

        loadingAppElement
          ?.getElementsByClassName('loading-sr-text')
          .item(0)
          ?.setAttribute('aria-hidden', 'true')

        const loadingFailedElement = loadingAppElement
          ?.getElementsByClassName('loading-failed')
          .item(0)

        loadingFailedElement?.classList.add('active')
        loadingFailedElement?.setAttribute('aria-hidden', 'false')

        return
      }

      loaded.value = true

      testFlags.set('applicationLoaded.loaded')
    }

    const config = ref<ConfigList>({} as ConfigList)

    const initializeConfigUpdateSubscription = (): void => {
      const scope = effectScope()
      scope.run(() => {
        const configUpdatesSubscription = new SubscriptionHandler(
          useConfigUpdatesSubscription({
            context: {
              subscription: {
                // Public subscription which is also needed on the login screen.
                keepAliveOnLogout: true,
              },
            },
          }),
        )

        configUpdatesSubscription.onResult((result) => {
          const updatedSetting = result.data?.configUpdates.setting
          if (updatedSetting) {
            config.value[updatedSetting.key] = updatedSetting.value
          } else {
            testFlags.set('useConfigUpdatesSubscription.subscribed')
          }
        })

        configUpdatesSubscriptionInitialized = true
      })
    }

    const getConfig = async (): Promise<void> => {
      const configQuery = getApplicationConfigQuery()

      // Without the config the application cannot start, so a failure has to stop the caller.
      const { data: result, error } = await configQuery.refetch()
      if (error) throw error

      if (result?.applicationConfig) {
        result.applicationConfig.forEach((item) => {
          config.value[item.key] = item.value
        })

        // app/assets/javascripts/app/config.coffee
        config.value.api_path = '/api/v1'
      }

      if (!configUpdatesSubscriptionInitialized) {
        initializeConfigUpdateSubscription()
      }
    }

    const resetAndGetConfig = async (): Promise<void> => {
      config.value = {} as ConfigList

      await getConfig()
    }

    const hasCustomProductBranding = computed(() =>
      Boolean(config.value.product_logo && config.value.product_logo !== 'logo.svg'),
    )

    // Import mode closes the instance to everyone except administrators, like maintenance mode does.
    const isMaintenanceModeActive = computed(() =>
      Boolean(config.value.maintenance_mode || config.value.import_mode),
    )

    // this is called right before router renders a page, - we remove "loading" element here instead of "setLoaded"
    // so we don't have a short period when App route is not fetched yet and we see a black screen
    const setInitialized = () => {
      initialized.value = true

      const appElement = document.getElementById('app')
      if (appElement) {
        appElement.dataset.loaded = 'true'
      }

      const loadingAppElement = document.getElementById('loading-app')
      loadingAppElement?.remove()
    }

    return {
      loaded,
      loading,
      setLoaded,
      config,
      initializeConfigUpdateSubscription,
      getConfig,
      resetAndGetConfig,
      hasCustomProductBranding,
      isMaintenanceModeActive,
      initialized,
      setInitialized,
    }
  },
  {
    requiresAuth: false,
  },
)
