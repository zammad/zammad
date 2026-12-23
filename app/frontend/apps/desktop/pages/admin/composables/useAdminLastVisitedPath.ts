// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useSessionStore } from '#shared/stores/session.ts'

import { adminPlugins } from '#desktop/pages/admin/views/Admin/plugins/index.ts'

import type { RouteLocationNormalized } from 'vue-router'

// The section is entered by its address only, which reloads the app: the page is kept in the session storage.
const storageKey = () => `admin-last-visited-path-${useSessionStore().userId}`

/**
 * Remembers the page of the route for the signed-in user, by its own path when it was reached by an alias.
 */
export const rememberAdminPath = (route: RouteLocationNormalized) => {
  const record = route.matched.at(-1)
  if (!record) return

  sessionStorage.setItem(storageKey(), (record.aliasOf ?? record).path)
}

// In the order of the sidebar: by category, then within the category.
const sidebarOrderedPlugins = [...adminPlugins].sort(
  (plugin1, plugin2) =>
    plugin1.category.order - plugin2.category.order || plugin1.order - plugin2.order,
)

/**
 * The page `/admin` opens: the last visited one, else the first one of the sidebar, of the pages
 *   the user may open. Nothing when none of them is part of the new interface yet.
 */
export const resolveAdminLandingPath = () => {
  const session = useSessionStore()

  const permittedPaths = sidebarOrderedPlugins
    .filter(
      ({ route }) =>
        !route.meta?.requiredPermission || session.hasPermission(route.meta.requiredPermission),
    )
    .map(({ route }) => `/admin/${route.path}`)

  const previousPath = sessionStorage.getItem(storageKey())

  if (previousPath && permittedPaths.includes(previousPath)) return previousPath

  return permittedPaths.at(0)
}
