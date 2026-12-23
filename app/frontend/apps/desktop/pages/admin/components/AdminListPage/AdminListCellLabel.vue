<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
defineProps<{
  isRowSelected?: boolean
}>()
</script>

<template>
  <CommonLabel
    class="block! truncate text-normal! group-hover:text-contrast! group-focus-visible:text-white! group-active:text-white! group-active:dark:text-white!"
    :class="{ 'text-contrast!': isRowSelected }"
  >
    <slot />
  </CommonLabel>
</template>
