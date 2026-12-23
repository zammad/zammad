// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { resolveAdminLandingPath } from './composables/useAdminLastVisitedPath.ts'
import { adminRoutes } from './views/Admin/plugins/index.ts'

import type { RouteRecordRaw } from 'vue-router'

const route: RouteRecordRaw[] = [
  {
    path: '/admin',
    name: 'Admin',
    component: () => import('./views/Admin.vue'),
    meta: {
      title: __('Administration'),
      icon: 'gear',
      requiresAuth: true,
      requiredPermission: ['admin.*'],
      pageKey: 'admin',
      permanentItem: true,
    },
    children: [
      {
        path: '',
        name: 'AdminLanding',
        component: () => import('./views/AdminLanding.vue'),
        // A guard rather than a redirect: it runs after the authentication, so the permissions are known.
        beforeEnter: () => {
          const path = resolveAdminLandingPath()

          return path ? { path, replace: true } : true
        },
        meta: {
          title: __('Administration'),
          requiresAuth: true,
          requiredPermission: ['admin.*'],
        },
      },
      ...adminRoutes,
    ],
  },
]

export default route
