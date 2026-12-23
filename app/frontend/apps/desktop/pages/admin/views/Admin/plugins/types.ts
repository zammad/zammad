// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { NavigationMenuCategory } from '#desktop/components/NavigationMenu/types.ts'

import type { RouteRecordRaw } from 'vue-router'

export interface AdminPlugin {
  label: string
  category: NavigationMenuCategory
  order: number
  keywords?: string
  route: RouteRecordRaw & { name: string }
}
