<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, nextTick, shallowRef, useTemplateRef } from 'vue'

import type { AiAgentExecution } from '#shared/graphql/types.ts'

import CommonAIFeedback from '#desktop/components/CommonAIFeedback/CommonAIFeedback.vue'
import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'

interface Props {
  // Missing for a change made before executions were linked to the history, and for a user who may not see it.
  execution?: Maybe<AiAgentExecution>
  // A history can hold several of these buttons, so each one names the changes it explains.
  changesId?: string
}

const props = defineProps<Props>()

const isExplained = shallowRef(false)
const hasRecentlyRated = shallowRef(false)

const hasProvidedFeedback = computed(
  () => !!props.execution?.analytics.usage?.userHasProvidedFeedback,
)

const explanationElement = useTemplateRef('explanation')

// The button is gone once it was used, so the focus moves on to what it revealed.
const explain = async () => {
  isExplained.value = true

  await nextTick()

  explanationElement.value?.focus()
}
</script>

<template>
  <div v-if="!isExplained" class="shrink-0 px-2">
    <CommonButton variant="tertiary" :aria-describedby="changesId" @click="explain">{{
      $t('Explain')
    }}</CommonButton>
  </div>

  <div
    v-else
    ref="explanation"
    class="basis-full rounded-sm px-2 pt-1 focus-visible-app-default"
    tabindex="-1"
  >
    <CommonLabel v-if="execution?.statedReason" class="block! text-contrast! italic" tag="p">
      {{ execution.statedReason }}
    </CommonLabel>
    <CommonLabel v-else class="block!" tag="p">
      {{ $t('No reason is available for this change.') }}
    </CommonLabel>

    <template v-if="execution">
      <CommonLabel size="small" class="block! py-2 text-muted!" tag="p">
        {{ $t('Be sure to check AI-generated content for accuracy.') }}
        <span v-if="!hasRecentlyRated">{{
          $t(
            hasProvidedFeedback
              ? 'You have already provided feedback, thank you.'
              : 'Any feedback on this result?',
          )
        }}</span>
      </CommonLabel>

      <!-- A history can hold many executions, so opening one does not count as a usage. -->
      <CommonAIFeedback
        :analytics-meta="execution.analytics"
        no-regeneration
        no-usage-tracking
        @rated="hasRecentlyRated = true"
      />
    </template>
  </div>
</template>
