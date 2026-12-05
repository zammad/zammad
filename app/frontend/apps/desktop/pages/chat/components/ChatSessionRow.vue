<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import CommonDateTime from '#shared/components/CommonDateTime/CommonDateTime.vue'
import CommonUserAvatar from '#shared/components/CommonUserAvatar/CommonUserAvatar.vue'
import { EnumChatSessionState } from '#shared/graphql/types.ts'

import { useChatAgentName } from '#desktop/entities/chat/composables/useChatAgentName.ts'
import type { ChatSession } from '#desktop/entities/chat/types.ts'
import { chatSessionTitle } from '#desktop/entities/chat/utils.ts'

interface Props {
  session: ChatSession
  showAgent?: boolean
}

const props = defineProps<Props>()

const title = computed(() => chatSessionTitle(props.session))

const agentName = useChatAgentName(() => props.session.user)

const agentLabel = computed(() =>
  props.session.state === EnumChatSessionState.Waiting ? __('Transferred from') : __('Agent'),
)

const agent = computed(() => (props.showAgent ? props.session.user : null))

// In a narrow window: three parts below each other, two next to each other.
const rowClasses = computed(() =>
  agent.value ? 'grid-cols-1 max-lg:not-first:mt-3' : 'grid-cols-2',
)

const dividerClasses = computed(() =>
  agent.value
    ? 'mx-3 border-t pt-2 lg:mx-0 lg:border-s lg:border-t-0 lg:px-3 lg:pt-0'
    : 'px-3 max-lg:relative max-lg:before:absolute max-lg:before:start-0 max-lg:before:top-1/2 max-lg:before:h-3 max-lg:before:-translate-y-1/2 max-lg:before:border-s max-lg:before:border-inherit lg:border-s',
)

// The city leads and is there only where a GeoIP backend knows it.
const location = computed(() =>
  [props.session.geoIp?.cityName, props.session.geoIp?.countryName].filter(Boolean).join(', '),
)
</script>

<template>
  <li
    class="col-span-full grid gap-y-2 py-2 odd:bg-blue-200 lg:grid-cols-subgrid lg:gap-y-0 odd:dark:bg-gray-700"
    :class="rowClasses"
  >
    <CommonLabel class="min-w-0 px-3 text-muted! lg:max-w-40 lg:min-w-32" size="small">
      <span v-tooltip.truncate.supportive="title" class="truncate">{{ title }}</span>
    </CommonLabel>

    <div
      class="flex flex-wrap items-center gap-x-0.5 border-neutral-100 text-[10px] whitespace-nowrap lg:min-w-40 lg:flex-nowrap lg:gap-x-2 lg:text-xs dark:border-gray-900"
      :class="dividerClasses"
    >
      <span class="flex text-muted">
        <CommonDateTime :date-time="session.createdAt" class="text-muted!" />
        <span v-if="location" class="lg:hidden" aria-hidden="true">,</span>
      </span>
      <CommonLabel v-if="location" class="gap-1 text-[10px]! text-muted! lg:text-xs!" size="small">
        {{ location }}
        <CommonIcon class="shrink-0 max-lg:size-2.5" name="globe" size="xs" decorative />
      </CommonLabel>
    </div>

    <div
      v-if="agent"
      class="flex flex-col justify-center gap-1 border-neutral-100 lg:min-w-44 dark:border-gray-900"
      :class="dividerClasses"
    >
      <CommonLabel size="xs" class="text-muted!">{{ $t(agentLabel) }}</CommonLabel>
      <div class="flex items-center gap-2">
        <CommonUserAvatar :entity="agent" size="small" />
        <CommonLabel size="small" class="max-w-40 text-base! lg:text-xs!">
          <span v-tooltip.truncate.supportive="agentName" class="truncate">{{ agentName }}</span>
        </CommonLabel>
      </div>
    </div>
  </li>
</template>
