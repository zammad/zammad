<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import CommonKeyboardShortcutKeys from '#shared/components/CommonKeyboardShortcutKeys/CommonKeyboardShortcutKeys.vue'
import type { KeyboardShortcutKey } from '#shared/composables/useKeyboardShortcut/types.ts'
import { useKeyboardShortcutHint } from '#shared/composables/useKeyboardShortcut/useKeyboardShortcutHint.ts'
import type { Link } from '#shared/types/router.ts'
import type { ObjectLike } from '#shared/types/utils.ts'

import type { Variant } from '#desktop/components/CommonPopoverMenu/types.ts'

export interface Props {
  label?: string
  ariaLabel?: string | ((entity?: ObjectLike) => string)
  labelPlaceholder?: string[]
  link?: Link
  linkExternal?: boolean
  openInNewTab?: boolean
  variant?: Variant
  icon?: string
  labelClass?: string
  iconClass?: string
  keyboardShortcut?: KeyboardShortcutKey
  hideKeyboardShortcutKeys?: boolean
}

const props = defineProps<Props>()

const { attribute: keyboardShortcutAttribute, steps: keyboardShortcutSteps } =
  useKeyboardShortcutHint(() => props.keyboardShortcut)

const variantClass = computed(() => {
  if (props.variant === 'secondary') return 'text-blue-800 dark:text-blue-800'
  if (props.variant === 'danger') return 'text-red-500 dark:text-red-500'
  return 'group-hover/item:text-contrast'
})

const iconColor = computed(() => {
  if (props.iconClass) return props.iconClass
  if (props.variant === 'secondary') return 'text-blue-800 dark:text-blue-800'
  if (props.variant === 'danger') return 'text-red-500 dark:text-red-500'
  return 'text-muted group-hover/item:text-contrast'
})
</script>

<template>
  <component
    :is="link ? 'CommonLink' : 'button'"
    :link="link"
    :external="link && linkExternal"
    :open-in-new-tab="link && openInNewTab"
    :aria-keyshortcuts="keyboardShortcutAttribute"
    class="group/item min-w-0 cursor-pointer leading-snug hover:no-underline!"
    data-test-id="popover-menu-item"
  >
    <slot name="leading" />
    <CommonLabel
      class="min-w-0 flex-1 gap-2 text-left"
      :class="[labelClass, variantClass]"
      :prefix-icon="icon"
      :icon-color="iconColor"
    >
      <!-- A disabled item explains itself in a tooltip of its own, which this one would cover. -->
      <span
        v-tooltip.truncate.supportive="
          label && !$attrs['aria-disabled'] ? $t(label, ...(labelPlaceholder || [])) : undefined
        "
        class="truncate"
      >
        <slot>{{ $t(label, ...(labelPlaceholder || [])) }}</slot>
      </span>
    </CommonLabel>
    <CommonIcon
      v-if="link && linkExternal"
      class="shrink-0"
      size="tiny"
      name="box-arrow-up-right"
      :class="iconColor"
    />
    <CommonKeyboardShortcutKeys
      v-if="keyboardShortcutSteps && !hideKeyboardShortcutKeys"
      class="ms-2"
      :steps="keyboardShortcutSteps"
      aria-hidden="true"
    />
  </component>
</template>
