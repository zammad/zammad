<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonEmptyMessage from '#desktop/components/CommonEmptyMessage/CommonEmptyMessage.vue'
import LayoutContent from '#desktop/components/layout/LayoutContent.vue'
import { useOpenClassicInterface } from '#desktop/composables/useOpenClassicInterface.ts'

const openClassicInterface = useOpenClassicInterface()
</script>

<template>
  <LayoutContent :breadcrumb-items="[{ label: __('Administration'), icon: 'gear' }]">
    <div class="flex flex-col items-center gap-4 pt-16">
      <CommonEmptyMessage
        :title="$t('Not available in the new interface yet')"
        :text="
          $t(
            'The parts of the administration you have access to are still in the classic interface.',
          )
        "
      />
      <CommonButton variant="primary" size="medium" @click="openClassicInterface('/#manage')">
        {{ $t('Open administration') }}
      </CommonButton>
    </div>
  </LayoutContent>
</template>
