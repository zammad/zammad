<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { omit } from 'lodash-es'

import { useEntity } from '#shared/entities/useEntity.ts'
import { EnumFormUpdaterId, EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'

import AdminListCellLabel from '#desktop/pages/admin/components/AdminListPage/AdminListCellLabel.vue'
import AdminListPage from '#desktop/pages/admin/components/AdminListPage/AdminListPage.vue'
import { defineAdminListConfig } from '#desktop/pages/admin/components/AdminListPage/defineAdminListConfig.ts'
import { useGroupAddMutation } from '#desktop/pages/admin/graphql/mutations/groupAdd.api.ts'
import { useGroupUpdateMutation } from '#desktop/pages/admin/graphql/mutations/groupUpdate.api.ts'
import { useGroupListQuery } from '#desktop/pages/admin/graphql/queries/groupList.api.ts'

// Nested groups are named by their path, e.g. "Sales › EMEA".
const { display: groupDisplay } = useEntity(EnumObjectManagerObjects.Group)

const config = defineAdminListConfig({
  name: 'Groups',
  entity: EnumObjectManagerObjects.Group,
  icon: 'people-fill',
  list: {
    query: useGroupListQuery,
    resultKey: 'groupList',
    columns: ['name'],
  },
  form: {
    addMutation: useGroupAddMutation,
    updateMutation: useGroupUpdateMutation,
    formUpdaterId: {
      create: EnumFormUpdaterId.FormUpdaterUpdaterGroupCreate,
      edit: EnumFormUpdaterId.FormUpdaterUpdaterGroupEdit,
    },
    changeFields: {
      note: {
        props: {
          meta: {
            mentionText: { disabled: true },
            mentionKnowledgeBase: { disabled: true },
            mentionUser: { disabled: true },
          },
        },
      },
    },
  },
  clone: (group) => ({
    ...omit(group, ['id', 'name']),
    nameLast: i18n.t('Clone: %s', group.nameLast as string),
  }),
  description: [
    __(
      'Groups sort tickets and decide which agents can see and work on them. Every ticket belongs to exactly one group.',
    ),
    __(
      'An inactive group can no longer be selected for tickets, and agents no longer get access to its tickets through it.',
    ),
  ],
  labels: {
    caption: __('Groups'),
    search: __('Search groups…'),
    new: __('New group'),
    createTitle: __('New group'),
    editTitle: __('Edit group'),
    createError: __('Group could not be created.'),
    updateError: __('Group could not be updated.'),
    emptyTitle: __('No groups yet'),
    emptyText: __('Create a group to get started.'),
  },
})
</script>

<template>
  <AdminListPage :config="config">
    <template #column-cell-name="{ item, isRowSelected }">
      <AdminListCellLabel :is-row-selected="isRowSelected">
        {{ groupDisplay?.(item) }}
      </AdminListCellLabel>
    </template>
  </AdminListPage>
</template>
