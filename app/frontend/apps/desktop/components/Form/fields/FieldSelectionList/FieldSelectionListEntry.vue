<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import CommonUserAvatar from '#shared/components/CommonUserAvatar/CommonUserAvatar.vue'
import { useTouchDevice } from '#shared/composables/useTouchDevice.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'

import type { SelectionListEntry } from './types.ts'

const props = defineProps<{
  entry: SelectionListEntry
  removeLabel: string
  disabled?: boolean
}>()

defineEmits<{
  remove: []
}>()

const { isTouchDevice } = useTouchDevice()

// A row is cut off after one line, so its tooltip carries the whole of it, secondary text included.
const fullLabel = computed(() =>
  props.entry.secondaryLabel
    ? `${props.entry.label} ${props.entry.secondaryLabel}`
    : props.entry.label,
)
</script>

<template>
  <li class="group flex min-h-6 shrink-0 items-center gap-3">
    <CommonUserAvatar v-if="entry.user" :entity="entry.user" size="xs" no-indicator />
    <CommonIcon
      v-else-if="entry.icon"
      :name="entry.icon"
      class="shrink-0 fill-normal"
      size="tiny"
      decorative
    />

    <CommonLabel class="grow text-contrast!">
      <span v-tooltip="fullLabel" class="line-clamp-1 break-all">
        {{ entry.label }}
        <span v-if="entry.secondaryLabel" class="text-stone-200 dark:text-neutral-500">
          {{ entry.secondaryLabel }}
        </span>
      </span>
    </CommonLabel>

    <CommonButton
      v-if="!disabled"
      v-tooltip="$t(removeLabel)"
      :class="{ 'opacity-0 transition-opacity': !isTouchDevice }"
      class="group-hover:opacity-100 focus:opacity-100"
      icon="x-lg"
      size="small"
      variant="remove"
      @click="$emit('remove')"
    />
  </li>
</template>
