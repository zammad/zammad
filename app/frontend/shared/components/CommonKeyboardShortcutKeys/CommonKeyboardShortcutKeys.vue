<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import CommonKeyboardShortcutKey from '#shared/components/CommonKeyboardShortcutKey/CommonKeyboardShortcutKey.vue'
import type { KeyboardShortcutPlatform } from '#shared/composables/useKeyboardShortcut/types.ts'

defineProps<{
  steps: string[][]
  platform?: KeyboardShortcutPlatform
}>()
</script>

<template>
  <span class="flex shrink-0 items-center gap-1">
    <template v-for="(step, stepIndex) in steps" :key="stepIndex">
      <CommonLabel v-if="stepIndex > 0" size="small">{{ $t('then') }}</CommonLabel>
      <span class="flex items-center gap-0.5">
        <CommonKeyboardShortcutKey
          v-for="displayKey in step"
          :key="displayKey"
          :display-key="displayKey"
          :platform="platform"
        />
      </span>
    </template>
  </span>
</template>
