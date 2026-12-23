// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { NavigationMenuCategory } from '#desktop/components/NavigationMenu/types.ts'

export const adminCategories = {
  manage: { label: __('Manage'), id: 'category-manage', order: 1000 },
  channels: { label: __('Channels'), id: 'category-channels', order: 2500 },
  settings: { label: __('Settings'), id: 'category-settings', order: 7000 },
  ai: { label: __('AI'), id: 'category-ai', order: 7500 },
  system: { label: __('System'), id: 'category-system', order: 8000 },
} satisfies Record<string, NavigationMenuCategory>
