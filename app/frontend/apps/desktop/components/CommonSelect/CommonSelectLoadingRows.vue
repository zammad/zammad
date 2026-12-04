<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import CommonSkeleton from '#desktop/components/CommonSkeleton/CommonSkeleton.vue'
</script>

<template>
  <div role="none">
    <div v-for="row in 3" :key="row" class="flex h-9 items-center px-2.5">
      <CommonSkeleton
        class="h-5 w-full"
        tabindex="-1"
        :style="{ 'animation-delay': `${row * 0.1}s` }"
      />
    </div>
  </div>
</template>
