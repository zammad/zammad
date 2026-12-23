// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getCurrentScope, onScopeDispose } from 'vue'
import { onBeforeRouteLeave, onBeforeRouteUpdate } from 'vue-router'

import { useConfirmation } from '#shared/composables/useConfirmation.ts'

interface AbortNavigationOptions {
  confirmCallback: () => void
  shouldConfirmNavigation: () => boolean
}

// The guards of the pages shown right now, for navigations the router does not see.
const activeGuards = new Set<AbortNavigationOptions>()

const confirmFor = async (guards: AbortNavigationOptions[]) => {
  const unsavedGuards = guards.filter((guard) => guard.shouldConfirmNavigation())
  if (!unsavedGuards.length) return true

  const { waitForVariantConfirmation } = useConfirmation()
  if (!(await waitForVariantConfirmation('unsaved'))) return false

  unsavedGuards.forEach((guard) => guard.confirmCallback())
  return true
}

/**
 * Asks about the unsaved changes of the shown pages before leaving the app, e.g. for a link to the
 *   classic interface. Resolves to whether the navigation may go on.
 */
export const confirmLeavingApp = () => confirmFor([...activeGuards])

export const useAbortNavigation = (options: AbortNavigationOptions) => {
  activeGuards.add(options)

  if (getCurrentScope()) onScopeDispose(() => activeGuards.delete(options))

  onBeforeRouteUpdate(() => confirmFor([options]))
  onBeforeRouteLeave(() => confirmFor([options]))
}
