// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed } from 'vue'
import { useRoute } from 'vue-router'

import type { BreadcrumbItem } from '#desktop/components/CommonBreadcrumb/types.ts'

interface SectionBreadcrumbPage {
  label: string
  category: { label: string }
  route: { name?: unknown }
}

/**
 * Builds the breadcrumb of the current page of a section with a secondary sidebar navigation from its
 *   plugin definition, so that the category and the page label stay in sync with the navigation.
 *
 * The category is contextual information without a route of its own, therefore it is intentionally
 *   rendered as plain text instead of a link.
 */
export const useSectionBreadcrumb = (pages: SectionBreadcrumbPage[], categoryIcon?: string) => {
  const route = useRoute()

  const page = computed(() => pages.find((item) => item.route.name === route.name))

  const breadcrumbItems = computed<BreadcrumbItem[]>(() => {
    if (!page.value) return []

    return [
      { label: page.value.category.label, ...(categoryIcon && { icon: categoryIcon }) },
      { label: page.value.label },
    ]
  })

  return { breadcrumbItems }
}
