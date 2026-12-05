<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import { EnumTicketStateColorCode } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'

export interface Props {
  colorCode: EnumTicketStateColorCode
  label: string
  pill?: boolean
}

const props = withDefaults(defineProps<Props>(), {
  pill: false,
})

const iconName = computed(() => {
  switch (props.colorCode) {
    case EnumTicketStateColorCode.Pending:
      return 'clock-history'
    case EnumTicketStateColorCode.PendingReached:
      return 'clock-fill'
    default:
      return 'ticket-state-circle'
  }
})

const textClass = computed(() => {
  switch (props.colorCode) {
    case EnumTicketStateColorCode.Closed:
      return 'text-green'
    case EnumTicketStateColorCode.Pending:
      return 'text-gray'
    case EnumTicketStateColorCode.Escalating:
      return 'text-red-bright'
    case EnumTicketStateColorCode.Open:
    case EnumTicketStateColorCode.PendingReached:
    default:
      return 'text-yellow'
  }
})

const backgroundClass = computed(() => {
  if (!props.pill) return

  switch (props.colorCode) {
    case EnumTicketStateColorCode.Closed:
      return 'bg-green-highlight'
    case EnumTicketStateColorCode.Pending:
      return 'bg-gray-highlight'
    case EnumTicketStateColorCode.Escalating:
      return 'bg-red-dark'
    case EnumTicketStateColorCode.Open:
    case EnumTicketStateColorCode.PendingReached:
    default:
      return 'bg-yellow-highlight'
  }
})

const stateLabel = computed(() => {
  const label = i18n.t(props.label)

  if (props.colorCode !== EnumTicketStateColorCode.PendingReached) return label

  return i18n.t('%s - reached', label)
})
</script>

<template>
  <div
    :class="[
      textClass,
      backgroundClass,
      {
        'rounded-sm py-1 ltr:pr-1.5 ltr:pl-1 rtl:pr-1 rtl:pl-1.5': pill,
      },
    ]"
    class="flex items-center select-none"
    role="group"
  >
    <CommonIcon
      :size="pill ? 'tiny' : 'base'"
      :label="$t('(state: %s)', stateLabel)"
      :name="iconName"
    />
    <div
      v-if="pill"
      class="text-xs leading-[14px] uppercase ltr:ml-[2px] rtl:mr-[2px]"
      aria-hidden="true"
    >
      {{ $t(label) }}
    </div>
  </div>
</template>
