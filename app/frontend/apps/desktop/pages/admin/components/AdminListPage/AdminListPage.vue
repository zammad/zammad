<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, type Ref, useTemplateRef } from 'vue'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonEmptyMessage from '#desktop/components/CommonEmptyMessage/CommonEmptyMessage.vue'
import { useFlyout } from '#desktop/components/CommonFlyout/useFlyout.ts'
import CommonInputSearch from '#desktop/components/CommonInputSearch/CommonInputSearch.vue'
import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'
import type { TableAdvancedItem } from '#desktop/components/CommonTable/types.ts'
import LayoutContent from '#desktop/components/layout/LayoutContent.vue'
import { useElementScroll } from '#desktop/composables/useElementScroll.ts'
import { useAdminBreadcrumb } from '#desktop/pages/admin/composables/useAdminBreadcrumb.ts'
import { useAdminTabs } from '#desktop/pages/admin/composables/useAdminTabs.ts'

import AdminListTable from './AdminListTable.vue'
import { useAdminDelete } from './useAdminDelete.ts'
import { useAdminList } from './useAdminList.ts'
import { useAdminObjectFlyout } from './useAdminObjectFlyout.ts'

import type { AdminListItem, AdminListPageConfig } from './types.ts'

interface Props {
  config: AdminListPageConfig
}

const props = defineProps<Props>()

const { breadcrumbItems } = useAdminBreadcrumb()
const { tabs, activeTab } = useAdminTabs()

const {
  search,
  orderBy,
  orderDirection,
  items,
  totalCount,
  loading,
  fetchNextPage,
  resort,
  refetch,
} = useAdminList(props.config.list.query, props.config.list.resultKey)

const { openCreate, openEdit, openClone } = useAdminObjectFlyout(props.config, () => refetch())
const { remove } = useAdminDelete(props.config, () => refetch())

const descriptionFlyoutName = `admin-${props.config.name.toLowerCase()}-description`

const descriptionFlyout = useFlyout({
  name: descriptionFlyoutName,
  component: () => import('./AdminListDescriptionFlyout.vue'),
})

const openDescription = () =>
  descriptionFlyout.open({
    name: descriptionFlyoutName,
    title: props.config.labels.caption,
    paragraphs: props.config.description,
  })

const tableItems = computed(() => items.value as TableAdvancedItem[])

const actions = computed<MenuItem[]>(() => [
  {
    key: 'edit',
    label: __('Edit'),
    icon: 'pencil',
    onClick: (item) => openEdit(item as AdminListItem),
  },
  ...(props.config.clone
    ? [
        {
          key: 'clone',
          label: __('Clone'),
          icon: 'files',
          onClick: (item) => openClone(item as AdminListItem),
        } satisfies MenuItem,
      ]
    : []),
  ...(props.config.actions || []),
  ...(remove
    ? [
        {
          key: 'delete',
          label: __('Delete'),
          icon: 'trash3',
          onClick: (item) => remove(item as AdminListItem),
        } satisfies MenuItem,
      ]
    : []),
])

const scrollContainer = useTemplateRef('scroll-container')

const { reachedTop } = useElementScroll(scrollContainer as Ref<HTMLDivElement>)
</script>

<template>
  <LayoutContent
    :tabs="tabs"
    :active-tab="activeTab"
    :breadcrumb-items="breadcrumbItems"
    no-scrollable
    content-padding
  >
    <template #headerRight>
      <div class="flex gap-2">
        <slot name="header-actions" />
        <CommonButton
          v-if="config.description"
          variant="tertiary"
          size="medium"
          @click="openDescription"
        >
          {{ $t('Description') }}
        </CommonButton>
        <CommonButton
          prefix-icon="plus-square-fill"
          variant="primary"
          size="medium"
          @click="openCreate"
        >
          {{ $t(config.labels.new) }}
        </CommonButton>
      </div>
    </template>

    <div class="flex h-full flex-col gap-3 overflow-hidden pt-px">
      <div class="px-4">
        <CommonInputSearch
          v-model="search"
          wrapper-class="rounded-lg w-full bg-blue-200 px-2.5 py-2 dark:bg-gray-700 hover:outline-1 hover:outline-blue-600
dark:hover:outline-blue-900 has-[input:focus]:outline-1 has-[input:focus]:outline-blue-800"
          :placeholder="config.labels.search"
          :label="config.labels.search"
          @keydown.esc.stop="search = ''"
        />
      </div>

      <div
        ref="scroll-container"
        class="relative grow overflow-y-auto px-4 pb-4 focus-visible:outline-none"
      >
        <AdminListTable
          :table-id="`admin-${config.name}`"
          :caption="$t(config.labels.caption)"
          :entity="config.entity"
          :headers="config.list.columns"
          :column-widths="config.list.columnWidths"
          :items="tableItems"
          :total-count="totalCount"
          :loading="loading"
          :order-by="orderBy"
          :order-direction="orderDirection"
          :actions="actions"
          :scroll-container="scrollContainer"
          :reached-scroll-top="reachedTop"
          @sort="resort"
          @load-more="fetchNextPage"
          @click-row="(item) => openEdit(item as AdminListItem)"
        >
          <template v-for="(_, slotName) in $slots" #[slotName]="slotProps">
            <slot :name="slotName" v-bind="slotProps ?? {}" />
          </template>

          <template #empty-list>
            <CommonEmptyMessage
              class="absolute top-1/2 w-full -translate-y-1/2 text-center ltr:left-1/2 ltr:-translate-x-1/2 rtl:right-1/2 rtl:translate-x-1/2"
              :title="search ? $t('No matching entries') : $t(config.labels.emptyTitle)"
              with-illustration
            >
              <CommonLabel v-if="search" tag="p" class="block! py-5">
                {{ $t('Try a different search term.') }}
              </CommonLabel>
              <!-- Without any record yet, the page has to explain the object itself. -->
              <div v-else class="mx-auto flex max-w-prose flex-col gap-2 py-5">
                <CommonLabel v-for="paragraph in config.description" :key="paragraph" tag="p">
                  {{ $t(paragraph) }}
                </CommonLabel>
                <CommonLabel tag="p">{{ $t(config.labels.emptyText) }}</CommonLabel>
              </div>
            </CommonEmptyMessage>
          </template>
        </AdminListTable>
      </div>
    </div>
  </LayoutContent>
</template>
