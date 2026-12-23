// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { AdminMenuItem } from '#desktop/components/layout/LayoutSidebar/LeftSidebar/types.ts'
import { useOpenClassicInterface } from '#desktop/composables/useOpenClassicInterface.ts'

export default {
  order: 100,
  key: 'admin',
  label: __('Administration'),
  permission: ['admin.*'],
  variant: 'neutral',
  icon: 'gear',
  // This is a transition solution, the actual link will be different.
  onClick: () => useOpenClassicInterface()('/#manage'),
} as AdminMenuItem
