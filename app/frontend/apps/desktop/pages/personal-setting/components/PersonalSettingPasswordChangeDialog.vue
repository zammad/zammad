<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import type { UserSession } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n/index.ts'

import CommonDialog from '#desktop/components/CommonDialog/CommonDialog.vue'
import CommonSimpleTable from '#desktop/components/CommonTable/CommonSimpleTable.vue'
import type { TableSimpleHeader, TableItem } from '#desktop/components/CommonTable/types.ts'

interface Props {
  // null stands for a list that could not be loaded.
  sessions: UserSession[] | null
  showTokenHint: boolean
  canManageAccessTokens: boolean
  canTerminate: boolean
}

const props = defineProps<Props>()

const emit = defineEmits<{
  close: [terminate: boolean]
}>()

const sessionTableHeaders: TableSimpleHeader[] = [
  {
    key: 'browser',
    label: __('Browser'),
    truncate: true,
  },
  {
    key: 'location',
    label: __('Location'),
    truncate: true,
  },
  {
    key: 'lastActiveAt',
    label: __('Most recent activity'),
    type: 'timestamp',
  },
]

const sessionTableItems = computed<TableItem[]>(() =>
  (props.sessions ?? []).map((session, index) => ({
    id: index,
    browser: [session.os, session.browser].filter(Boolean).join(', ') || i18n.t('Unknown'),
    location: session.location || i18n.t('Unknown'),
    lastActiveAt: session.lastActiveAt,
  })),
)
</script>

<template>
  <CommonDialog
    name="password-change"
    :header-title="__('Password changed')"
    :footer-action-options="
      canTerminate
        ? {
            actionLabel: __('Sign out everywhere else'),
            cancelLabel: __('Stay signed in'),
          }
        : { hideCancelButton: true }
    "
    @close="emit('close', canTerminate && $event === false)"
  >
    <div class="flex w-150 max-w-full flex-col gap-4 text-start">
      <CommonLabel v-if="canTerminate">{{
        $t('Do you want to sign out everywhere else as well?')
      }}</CommonLabel>
      <!-- The dialog does not scroll, so a long list would push its buttons off the screen. -->
      <div v-if="sessions?.length" class="max-h-[50vh] overflow-y-auto">
        <CommonSimpleTable
          :caption="$t('Other sessions')"
          :headers="sessionTableHeaders"
          :items="sessionTableItems"
          class="min-w-150"
          show-caption
        />
      </div>
      <template v-if="showTokenHint">
        <CommonLabel v-if="canManageAccessTokens">{{
          $t(
            'Your personal access tokens are not affected. If you are in doubt about them, delete them under Token access.',
          )
        }}</CommonLabel>
        <CommonLabel v-else>{{
          $t(
            'Your personal access tokens are not affected. If you are in doubt about them, contact your administrator.',
          )
        }}</CommonLabel>
      </template>
    </div>
  </CommonDialog>
</template>
