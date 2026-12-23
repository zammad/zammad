<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { omit } from 'lodash-es'

import { useEntity } from '#shared/entities/useEntity.ts'
import {
  type AdminTextModuleAttributesFragment,
  EnumFormUpdaterId,
  EnumObjectManagerObjects,
} from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'

import AdminListCellLabel from '#desktop/pages/admin/components/AdminListPage/AdminListCellLabel.vue'
import AdminListPage from '#desktop/pages/admin/components/AdminListPage/AdminListPage.vue'
import { defineAdminListConfig } from '#desktop/pages/admin/components/AdminListPage/defineAdminListConfig.ts'
import { useTextModuleAddMutation } from '#desktop/pages/admin/graphql/mutations/textModuleAdd.api.ts'
import { useTextModuleDeleteMutation } from '#desktop/pages/admin/graphql/mutations/textModuleDelete.api.ts'
import { useTextModuleUpdateMutation } from '#desktop/pages/admin/graphql/mutations/textModuleUpdate.api.ts'
import { useTextModuleListQuery } from '#desktop/pages/admin/graphql/queries/textModuleList.api.ts'

const { display: groupDisplay } = useEntity(EnumObjectManagerObjects.Group)

const groupNames = ({ groupNames }: AdminTextModuleAttributesFragment) => {
  if (!groupNames?.length) return '-'

  return groupNames.map((name) => groupDisplay?.({ name })).join(', ')
}

const config = defineAdminListConfig({
  name: 'TextModules',
  entity: 'TextModule',
  icon: 'text-modules',
  list: {
    query: useTextModuleListQuery,
    resultKey: 'textModuleList',
    columns: ['name', 'keywords', 'content', 'group_ids'],
  },
  form: {
    addMutation: useTextModuleAddMutation,
    updateMutation: useTextModuleUpdateMutation,
    fields: () => [
      { name: 'name', required: true },
      { name: 'keywords' },
      { name: 'content', required: true },
      { name: 'group_ids' },
      { name: 'note' },
      { name: 'active' },
    ],
    formUpdaterId: {
      create: EnumFormUpdaterId.FormUpdaterUpdaterTextModuleCreate,
      edit: EnumFormUpdaterId.FormUpdaterUpdaterTextModuleEdit,
    },
  },
  delete: {
    mutation: useTextModuleDeleteMutation,
    title: __('Delete text module'),
    text: __(
      'Do you really want to delete the text module "%s"? Agents can no longer insert it into replies. Replies which already contain its text stay as they are.',
    ),
    successMessage: __('Text module has been deleted.'),
    errorMessage: __('Text module could not be deleted.'),
  },
  clone: (textModule) => ({
    ...omit(textModule, ['id', 'name']),
    name: i18n.t('Clone: %s', textModule.name as string),
  }),
  description: [
    __(
      'Text modules are prepared texts that agents insert into a reply by typing :: and a keyword. They can contain variables, like the name of the customer.',
    ),
    __('An inactive text module is no longer offered to agents.'),
  ],
  labels: {
    caption: __('Text modules'),
    search: __('Search text modules…'),
    new: __('New text module'),
    createTitle: __('New text module'),
    editTitle: __('Edit text module'),
    createError: __('Text module could not be created.'),
    updateError: __('Text module could not be updated.'),
    emptyTitle: __('No text modules yet'),
    emptyText: __('Create a text module to answer faster with prepared texts.'),
  },
})
</script>

<template>
  <AdminListPage :config="config">
    <template #column-cell-group_ids="{ item, isRowSelected }">
      <AdminListCellLabel :is-row-selected="isRowSelected">
        {{ groupNames(item as AdminTextModuleAttributesFragment) }}
      </AdminListCellLabel>
    </template>
  </AdminListPage>
</template>
