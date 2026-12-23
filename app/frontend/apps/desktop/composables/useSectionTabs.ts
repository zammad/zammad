// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed } from 'vue'
import { useRoute } from 'vue-router'

import { useSessionStore } from '#shared/stores/session.ts'
import type { UserData } from '#shared/types/store.ts'

import type { NavigationTab } from '#desktop/components/CommonTabs/types.ts'

import type { RouteRecordRaw } from 'vue-router'

interface SectionTabPage {
  label: string
  route: RouteRecordRaw & { name: string }
  show?: (currentUser?: Maybe<UserData>) => boolean
}

/**
 * Turns the pages of a section into tabs, the navigation for small screens where the secondary sidebar is hidden.
 */
export const useSectionTabs = (pages: () => SectionTabPage[]) => {
  const session = useSessionStore()
  const route = useRoute()

  const tabs = computed<NavigationTab[]>(() =>
    pages()
      .filter((page) => {
        if (
          page.route.meta?.requiredPermission &&
          !session.hasPermission(page.route.meta.requiredPermission)
        )
          return false

        if (page.show) return page.show(session.user)

        return true
      })
      .map((page) => ({
        label: page.label,
        key: page.route.name,
        link: { name: page.route.name },
      })),
  )

  const activeTab = computed(() => (typeof route.name === 'string' ? route.name : ''))

  return { tabs, activeTab }
}
