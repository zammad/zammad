<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { toRef } from 'vue'

import { useUserTaskbarTab } from '#desktop/composables/useUserTaskbarTab.ts'

import type { UserTaskbarTabEntityProps } from './types.ts'

const props = defineProps<UserTaskbarTabEntityProps>()

const { tabLinkInstance, taskbarTabActive } = useUserTaskbarTab(toRef(props, 'taskbarTab'))
</script>

<template>
  <CommonLink
    v-if="taskbarTabLink"
    ref="tabLinkInstance"
    v-tooltip="$t('This object could not be found.')"
    class="flex grow items-center gap-2 px-2 py-3 focus-visible-app-default group-hover/tab:bg-blue-600 hover:no-underline! focus-visible:rounded-md group-hover/tab:dark:bg-blue-900"
    :class="{
      ['bg-blue-800! text-white']: taskbarTabActive,
      'rounded-lg!': !collapsed,
    }"
    :link="taskbarTabLink"
    internal
  >
    <CommonIcon
      name="emoji-dizzy"
      size="tiny"
      class="shrink-0 text-normal"
      :class="{
        'text-white!': taskbarTabActive,
      }"
      decorative
    />

    <CommonLabel
      class="block! truncate text-gray-300 group-hover/tab:text-white dark:text-neutral-400"
      :class="{
        'text-white!': taskbarTabActive,
      }"
    >
      {{ $t('Not found') }}
    </CommonLabel>
  </CommonLink>
</template>

<style scoped>
.router-link-active span {
  color: var(--color-white);
}
</style>
