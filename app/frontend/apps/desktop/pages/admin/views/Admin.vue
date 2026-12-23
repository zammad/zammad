<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import LayoutSidebar from '#desktop/components/layout/LayoutSidebar.vue'
import { SidebarName } from '#desktop/components/layout/types.ts'
import { useSectionPageCache } from '#desktop/composables/useSectionPageCache.ts'
import AdminSidebar from '#desktop/pages/admin/components/AdminSidebar.vue'
import { rememberAdminPath } from '#desktop/pages/admin/composables/useAdminLastVisitedPath.ts'

const cacheOnlyCurrentPage = useSectionPageCache()

defineOptions({
  beforeRouteEnter(to) {
    rememberAdminPath(to)

    return true
  },

  beforeRouteUpdate(to) {
    rememberAdminPath(to)

    return true
  },
})
</script>

<template>
  <div class="grid h-full grid-cols-1 lg:grid-cols-[260px_1fr]">
    <LayoutSidebar
      id="admin-sidebar"
      class="hidden lg:flex"
      :aria-label="$t('second level navigation sidebar')"
      :name="SidebarName.Admin"
      background-variant="secondary"
    >
      <AdminSidebar />
    </LayoutSidebar>

    <RouterView #default="{ Component }">
      <KeepAlive :include="cacheOnlyCurrentPage(Component)">
        <component :is="Component" />
      </KeepAlive>
    </RouterView>
  </div>
</template>
