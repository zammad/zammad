// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { adminCategories } from '#desktop/pages/admin/categories.ts'

import type { AdminPlugin } from './types.ts'

export default <AdminPlugin>{
  label: __('Groups'),
  category: adminCategories.manage,
  order: 1500,
  keywords: __('groups,group,email address,signature,follow-up'),
  route: {
    path: 'groups',
    alias: '/manage/groups',
    name: 'AdminGroups',
    component: () => import('#desktop/pages/admin/views/AdminGroups.vue'),
    meta: {
      title: __('Groups'),
      requiresAuth: true,
      requiredPermission: 'admin.group',
    },
  },
}
