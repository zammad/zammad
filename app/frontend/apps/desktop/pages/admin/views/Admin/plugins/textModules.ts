// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { adminCategories } from '#desktop/pages/admin/categories.ts'

import type { AdminPlugin } from './types.ts'

export default <AdminPlugin>{
  label: __('Text modules'),
  category: adminCategories.manage,
  order: 2300,
  keywords: __('text modules,text module,snippets,templates,placeholders'),
  route: {
    path: 'text-modules',
    alias: '/manage/text_modules',
    name: 'AdminTextModules',
    component: () => import('#desktop/pages/admin/views/AdminTextModules.vue'),
    meta: {
      title: __('Text modules'),
      requiresAuth: true,
      requiredPermission: 'admin.text_module',
    },
  },
}
