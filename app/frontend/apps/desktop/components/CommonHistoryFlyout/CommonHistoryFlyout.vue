<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, useTemplateRef, nextTick, watch } from 'vue'

import type { EnumObjectManagerObjects, HistoryGroup } from '#shared/graphql/types.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import type { QueryOperationReturn } from '#shared/types/server/apollo/handler.ts'

import CommonDivider from '#desktop/components/CommonDivider/CommonDivider.vue'
import CommonFlyout from '#desktop/components/CommonFlyout/CommonFlyout.vue'
import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'

import CommonHistoryFlyoutSkeleton from './CommonHistoryFlyoutSkeleton.vue'
import HistoryEventHeader from './HistoryEventHeader.vue'
import HistoryRecord from './HistoryRecord.vue'
import { useHistoryEvents } from './useHistoryEvents.ts'

import type { OperationVariables } from '@apollo/client'

interface HistoryQueryResult {
  [key: string]: Array<HistoryGroup> | undefined
}

export interface Props {
  name: string
  query: () => QueryOperationReturn<HistoryQueryResult, OperationVariables>
  type: EnumObjectManagerObjects
  title?: string
}

const props = defineProps<Props>()

const historyQuery = new QueryHandler(props.query())
const historyQueryResult = historyQuery.result()

const historyData = computed(() =>
  historyQueryResult.value
    ? (Object.values(historyQueryResult.value).flat() as HistoryGroup[])
    : null,
)

const isLoadingHistory = historyQuery.loadingWithoutCachedResult()

const { issuedByAIAgent } = useHistoryEvents()

// An AI agent's record starts with its own line, in the AI gradient.
const hasDividerBelow = (records: HistoryGroup['records'], index: number) => {
  const nextRecord = records[index + 1]

  return !!nextRecord && !issuedByAIAgent(nextRecord.issuer)
}

const historyContainerElement = useTemplateRef('history-container')

watch(
  [historyContainerElement, isLoadingHistory],
  (newValue) => {
    if (!newValue) return

    nextTick(() => {
      historyContainerElement.value?.scrollIntoView({
        behavior: 'instant',
        block: 'end',
      })
    })
  },
  { flush: 'post' },
)
</script>

<template>
  <CommonFlyout
    :header-title="title ?? __('History')"
    header-icon="clock-history"
    size="large"
    :name="name"
    hide-footer
  >
    <CommonLoader :loading="isLoadingHistory" no-transition>
      <template #skeleton>
        <div class="w-full space-y-8 ltr:left-0 rtl:right-0">
          <CommonHistoryFlyoutSkeleton v-for="n in 3" :key="n" :line="5 - n" />
        </div>
      </template>
      <div ref="history-container">
        <div
          v-for="(entry, idxAll) in historyData"
          :key="`${entry.createdAt}-${idxAll}`"
          class="my-3"
          :class="{
            'mt-0': idxAll === 0,
          }"
        >
          <HistoryEventHeader :created-at="entry.createdAt" />

          <div
            v-for="(record, idxRecord) in entry.records"
            :key="`${'id' in record.issuer ? record.issuer.id : record.issuer.klass}-${idxRecord}`"
            :class="{
              'rounded-b-none': idxRecord !== entry.records.length - 1,
              'rounded-tr-none': idxRecord === entry.records.length - 1 && entry.records.length > 1,
              'border-b-0': idxRecord !== entry.records.length - 1,
              'border-t-0': idxRecord === entry.records.length - 1 && entry.records.length > 1,
            }"
            class="rounded-lg rounded-tl-none border border-neutral-100 bg-blue-200 pb-1 dark:border-gray-700 dark:bg-gray-700 print:border-black"
          >
            <HistoryRecord
              :record="record"
              :first="idxRecord === 0"
              :last="idxRecord === entry.records.length - 1"
            />

            <CommonDivider
              v-if="hasDividerBelow(entry.records, idxRecord)"
              class="mt-2 px-2"
              variant="gray"
              alternative-background
            />
          </div>
        </div>
      </div>
    </CommonLoader>
  </CommonFlyout>
</template>
