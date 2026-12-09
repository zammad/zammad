<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import {
  getKeyboardShortcutKeyDisplay,
  getKeyboardShortcutPlatform,
} from '#shared/composables/useKeyboardShortcut/keyboardShortcutKeys.ts'
import type { KeyboardShortcutPlatform } from '#shared/composables/useKeyboardShortcut/types.ts'

const props = withDefaults(
  defineProps<{
    displayKey: string
    platform?: KeyboardShortcutPlatform
  }>(),
  {
    platform: () => getKeyboardShortcutPlatform(),
  },
)

const key = computed(() => getKeyboardShortcutKeyDisplay(props.displayKey, props.platform))
</script>

<template>
  <kbd class="keyboard-shortcut-key">
    <template v-if="key.icon">
      <CommonIcon :name="key.icon" size="xs" decorative />
      <span class="sr-only">{{ key.label }}</span>
    </template>
    <template v-else>{{ key.label }}</template>
  </kbd>
</template>
