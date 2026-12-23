<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import CommonFlyout from '#desktop/components/CommonFlyout/CommonFlyout.vue'

interface Props {
  name: string
  title: string
  paragraphs: string[]
}

defineProps<Props>()
</script>

<template>
  <CommonFlyout
    :name="name"
    :header-title="title"
    header-icon="info-circle"
    :footer-action-options="{ hideActionButton: true, cancelLabel: __('Close') }"
  >
    <div class="flex flex-col gap-3">
      <CommonLabel v-for="(paragraph, index) in paragraphs" :key="index" tag="p">
        {{ $t(paragraph) }}
      </CommonLabel>
    </div>
  </CommonFlyout>
</template>
