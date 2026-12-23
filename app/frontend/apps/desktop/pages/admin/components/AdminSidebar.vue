<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import NavigationMenu from '#desktop/components/NavigationMenu/NavigationMenu.vue'
import {
  adminNavigationCategories,
  adminNavigationEntries,
} from '#desktop/pages/admin/views/Admin/plugins/index.ts'
</script>

<template>
  <NavigationMenu :categories="adminNavigationCategories" :entries="adminNavigationEntries" />
</template>
