// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { adminCategories } from '#desktop/pages/admin/categories.ts'

import type { AdminPlugin } from './types.ts'

export default <AdminPlugin>{
  label: __('Branding'),
  category: adminCategories.settings,
  order: 1200,
  keywords: __('branding,product name,organization,logo,locale,timezone,date format'),
  route: {
    path: 'settings/branding',
    alias: '/settings/branding',
    name: 'AdminSettingsBranding',
    component: () => import('#desktop/pages/admin/views/AdminSettingsBranding.vue'),
    meta: {
      title: __('Branding'),
      requiresAuth: true,
      requiredPermission: 'admin.branding',
    },
  },
}
