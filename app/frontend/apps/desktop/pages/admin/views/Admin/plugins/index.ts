// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type {
  NavigationMenuCategory,
  NavigationMenuEntry,
} from '#desktop/components/NavigationMenu/types.ts'

import type { AdminPlugin } from './types.ts'

const modules = import.meta.glob<AdminPlugin>(
  ['./**/*.ts', '!./**/index.ts', '!./types.ts', '!./__tests__/**/*.ts'],
  {
    eager: true,
    import: 'default',
  },
)

const plugins = Object.values(modules).sort((p1, p2) => p1.order - p2.order)

export const adminPlugins = plugins

export const adminNavigationCategories = plugins
  .reduce<NavigationMenuCategory[]>((categories, plugin) => {
    if (!categories.some((category) => category.id === plugin.category.id))
      categories.push(plugin.category)

    return categories
  }, [])
  .sort((c1, c2) => c1.order - c2.order)

export const adminNavigationEntries = plugins.reduce<Record<string, NavigationMenuEntry[]>>(
  (entries, plugin) => {
    entries[plugin.category.label] ||= []
    entries[plugin.category.label].push({
      label: plugin.label,
      keywords: plugin.keywords,
      route: plugin.route,
    })

    return entries
  },
  {},
)

export const adminRoutes = plugins.map((plugin) => plugin.route)
