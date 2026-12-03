<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { useElementSize } from '@vueuse/core'
import { computed, useTemplateRef } from 'vue'

import CommonPopoverWithTrigger from '#desktop/components/CommonPopover/CommonPopoverWithTrigger.vue'

import ChatCountBadge from './ChatCountBadge.vue'

interface Props {
  label: string
  icon: string
  count: number
  // The icon-only trigger has no text of its own.
  triggerLabel: string
  highlight?: boolean
  // Label and count take the next waiting customer, like in the old interface.
  acceptable?: boolean
  acceptDisabled?: boolean
  // Why the tab takes no customer, in place of its hint.
  acceptDisabledReason?: string
}

const props = defineProps<Props>()

const emit = defineEmits<{
  accept: []
}>()

const isAcceptActive = computed(() => props.acceptable && !props.acceptDisabled)

const acceptHint = computed(() => {
  if (!props.acceptable) return undefined

  return props.acceptDisabledReason ?? __('Accept next')
})

// The popover is not a child of the page, so the width of the page cannot hide its heading: the
//   heading follows the label, which is down to a pixel where the toolbar shows the icon instead.
const { width: labelWidth } = useElementSize(useTemplateRef('label'))

const isLabelHidden = computed(() => labelWidth.value <= 1)
</script>

<template>
  <div
    class="flex flex-1 items-center justify-center gap-1 rounded-full px-3.5 py-1 @chat-toolbar-labels:flex-none @chat-toolbar-labels:justify-start"
    :class="{ 'bg-white dark:bg-gray-200': isAcceptActive }"
  >
    <component
      :is="acceptable ? 'button' : 'div'"
      v-tooltip.supportive="acceptHint && $t(acceptHint)"
      :type="acceptable ? 'button' : undefined"
      :aria-disabled="acceptable && acceptDisabled ? 'true' : undefined"
      class="flex items-center gap-1 rounded-full focus-visible-app-default"
      :class="{ 'cursor-pointer': isAcceptActive }"
      @click="isAcceptActive && emit('accept')"
    >
      <CommonIcon
        class="text-contrast @chat-toolbar-labels:hidden"
        :name="icon"
        size="tiny"
        decorative
      />
      <CommonLabel
        ref="label"
        size="large"
        class="sr-only text-contrast @chat-toolbar-labels:not-sr-only"
        >{{ label }}</CommonLabel
      >
      <ChatCountBadge :count="count" :highlight="highlight" />
    </component>
    <CommonPopoverWithTrigger
      class="relative rounded-full outline-offset-1 after:absolute after:-inset-y-3 after:-inset-s-1 after:-inset-e-3 focus-visible:outline-2"
      orientation="bottom"
      placement="arrowStart"
      wide
      :aria-label="triggerLabel"
    >
      <template #popover-content>
        <div class="max-h-96 w-max max-w-full min-w-full overflow-y-auto p-3">
          <CommonLabel v-if="isLabelHidden" class="mb-2 flex!" tag="h2">{{ label }}</CommonLabel>
          <slot />
        </div>
      </template>

      <CommonIcon name="info-circle" size="xs" decorative />
    </CommonPopoverWithTrigger>
  </div>
</template>
