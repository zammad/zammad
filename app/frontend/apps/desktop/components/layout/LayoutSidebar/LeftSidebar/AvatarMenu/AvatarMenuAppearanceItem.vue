<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, toRef, useTemplateRef } from 'vue'

import CommonKeyboardShortcutKeys from '#shared/components/CommonKeyboardShortcutKeys/CommonKeyboardShortcutKeys.vue'
import { useKeyboardShortcutHint } from '#shared/composables/useKeyboardShortcut/useKeyboardShortcutHint.ts'

import CommonPopoverMenuItem, {
  type Props,
} from '#desktop/components/CommonPopoverMenu/CommonPopoverMenuItem.vue'
import ThemeSwitch from '#desktop/components/ThemeSwitch/ThemeSwitch.vue'
import { useThemeStore } from '#desktop/stores/theme.ts'

const props = defineProps<Props>()

defineOptions({ inheritAttrs: false })

const { steps: keyboardShortcutSteps } = useKeyboardShortcutHint(() => props.keyboardShortcut)

const themeSwitchInstance = useTemplateRef('theme-switch')

const cycleThemeSwitchValue = () => {
  themeSwitchInstance.value?.cycleValue()
}

const themeStore = useThemeStore()
const { updateTheme } = themeStore
const currentTheme = toRef(themeStore, 'currentTheme')

const modelTheme = computed({
  get: () => currentTheme.value,
  set: (theme) => updateTheme(theme),
})
</script>

<template>
  <div class="flex min-w-0 grow">
    <!-- The design draws the keys after the switch, outside the item. -->
    <CommonPopoverMenuItem
      v-bind="{ ...$props, ...$attrs }"
      hide-keyboard-shortcut-keys
      @click="cycleThemeSwitchValue"
    />
    <div class="flex items-center gap-2 px-2">
      <ThemeSwitch
        ref="theme-switch"
        v-model="modelTheme"
        class="hover:outline-blue-300 dark:hover:outline-blue-950"
        size="small"
      />
      <CommonKeyboardShortcutKeys
        v-if="keyboardShortcutSteps"
        :steps="keyboardShortcutSteps"
        aria-hidden="true"
      />
    </div>
  </div>
</template>
