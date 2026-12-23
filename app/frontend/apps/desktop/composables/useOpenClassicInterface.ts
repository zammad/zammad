// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { confirmLeavingApp } from '#shared/composables/useAbortNavigation.ts'
import { navigateTo } from '#shared/utils/navigation.ts'

import { initializeBetaUi } from '#desktop/components/BetaUi/composables/useBetaUi.ts'

/**
 * Opens a page of the classic interface, after asking about unsaved changes: the router guards do not see
 *   this navigation. The beta switch would send the user straight back here, so it is cleared on the way.
 */
export const useOpenClassicInterface = () => {
  const { switchValue, clearSwitchAndRedirect } = initializeBetaUi()

  return async (url: string) => {
    if (!(await confirmLeavingApp())) return

    if (switchValue.value) clearSwitchAndRedirect(url)
    else navigateTo(url)
  }
}
