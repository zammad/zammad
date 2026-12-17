<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, useId } from 'vue'

import type {
  HistoryRecord,
  HistoryRecordEvent,
  HistoryRecordIssuer,
} from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n/index.ts'

import HistoryAIAgentExecution from './HistoryAIAgentExecution.vue'
import HistoryEvent from './HistoryEvent.vue'
import HistoryEventIssuer from './HistoryEventIssuer.vue'
import { useHistoryEvents } from './useHistoryEvents.ts'

interface Props {
  record: HistoryRecord
  // The first record of its time group has no record above it to keep a distance to.
  first?: boolean
  // The last record of its time group sits on the edge of the group's background.
  last?: boolean
}

const props = defineProps<Props>()

const { issuedByAIAgent } = useHistoryEvents()

const isAIAgentRecord = computed(() => issuedByAIAgent(props.record.issuer))

// Alone in its time group, an AI agent's record needs no line to set it apart from other changes.
const isAlone = computed(() => props.first && props.last)

const changesId = useId()
</script>

<template>
  <!-- Padding, as a margin would collapse through the record and open a gap above it. -->
  <div v-if="isAIAgentRecord && !isAlone" class="px-2 pb-1" :class="first ? 'pt-2' : 'pt-1'">
    <hr class="h-px border-0 bg-(image:--gradient-ai)" />
  </div>

  <HistoryEventIssuer :issuer="record.issuer as HistoryRecordIssuer" />

  <!-- The button to explain an AI agent's changes sits in the row of the last one, what it reveals below them. -->
  <!-- Its background needs room to the changes when it wraps, and to the edge of the group. -->
  <div
    class="flex flex-wrap items-end"
    :class="{ 'gap-y-1': isAIAgentRecord, 'pb-1': isAIAgentRecord && last }"
  >
    <!-- As high as the button also after it is gone, so the changes do not move. -->
    <div
      :id="changesId"
      class="min-w-0 grow"
      :class="{ 'flex min-h-7 flex-col justify-center': isAIAgentRecord }"
    >
      <HistoryEvent
        v-for="(event, idxEvent) in record.events"
        :key="`${event.createdAt}-${idxEvent}`"
        v-tooltip="i18n.dateTimeISO(event.createdAt)"
        :event="event as HistoryRecordEvent"
      />
    </div>

    <HistoryAIAgentExecution
      v-if="isAIAgentRecord"
      :execution="record.aiAgentExecution"
      :changes-id="changesId"
    />
  </div>
</template>
