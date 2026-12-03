// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createApp } from 'vue'

import '#desktop/styles/main.css'
import '#desktop/styles/custom/index.ts'

import { initializeAppName } from '#shared/composables/useAppName.ts'
import { initializeTwoFactorPlugins } from '#shared/entities/two-factor/composables/initializeTwoFactorPlugins.ts'
import initializeGlobalComponents from '#shared/initializer/globalComponents.ts'
import initializeGlobalProperties from '#shared/initializer/globalProperties.ts'
import { startApplication } from '#shared/initializer/startApplication.ts'
import initializeStoreSubscriptions from '#shared/initializer/storeSubscriptions.ts'
import { setCurrentRouter } from '#shared/router/router.ts'
import initializeStore from '#shared/stores/index.ts'
import { useSessionStore } from '#shared/stores/session.ts'

import { twoFactorConfigurationPluginLookup } from '#desktop/entities/two-factor-configuration/plugins/index.ts'
import { initializeForm, initializeFormFields } from '#desktop/form/index.ts'
import { initializeDesktopVisuals } from '#desktop/initializer/desktopVisuals.ts'
import { initializeDesktopIcons } from '#desktop/initializer/initializeDesktopIcons.ts'
import { initializeGlobalComponentStyles } from '#desktop/initializer/initializeGlobalComponentStyles.ts'
import initializeGlobalDirectives from '#desktop/initializer/initializeGlobalDirectives.ts'
import { initializeKeyboardShortcutReach } from '#desktop/initializer/initializeKeyboardShortcutReach.ts'
import { ensureAfterAuth } from '#desktop/pages/authentication/after-auth/composable/useAfterAuthPlugins.ts'
import initializeRouter from '#desktop/router/index.ts'
import initializeApolloClient from '#desktop/server/apollo/index.ts'
import { useThemeStore } from '#desktop/stores/theme.ts'

import AppDesktop from './AppDesktop.vue'
import { setCurrentApp } from './currentApp.ts'
import { preloadComponents } from './initializer/preloadComponents.ts'

export const mountApp = async () => {
  const app = createApp(AppDesktop)

  // Remember the current created app.
  setCurrentApp(app)

  initializeAppName('desktop')
  initializeApolloClient(app)

  // The initial navigation starts with the router, and route redirects may use stores.
  initializeStore(app)

  const router = initializeRouter(app)

  // Remember the initialized router.
  setCurrentRouter(router)

  initializeDesktopIcons()
  initializeForm(app)
  initializeFormFields()
  preloadComponents()
  initializeGlobalComponentStyles()
  initializeGlobalComponents(app)
  initializeGlobalProperties(app)
  initializeGlobalDirectives(app)
  initializeKeyboardShortcutReach(app)
  initializeStoreSubscriptions()
  initializeDesktopVisuals()
  initializeTwoFactorPlugins(twoFactorConfigurationPluginLookup)

  await startApplication()

  // sync theme so the store is initialized, and user (if exists) and DOM have the same value
  useThemeStore().syncTheme()

  if (VITE_TEST_MODE) {
    await import('#shared/initializer/initializeFakeTimer.ts')
  }

  app.mount('#app')

  const { afterAuth } = useSessionStore()

  if (afterAuth) {
    await ensureAfterAuth(router, afterAuth)
  }
}
