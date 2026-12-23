<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, toRef, watch } from 'vue'

import type { AvatarUser } from '#shared/components/CommonUserAvatar/types.ts'
import EntityAttributeContent from '#shared/components/EntityAttributes/EntityAttribute.vue'
import type { EntityAttribute } from '#shared/entities/core/attributes/types/store.ts'
import type { TicketByList } from '#shared/entities/ticket/types.ts'
import { isSystemUser } from '#shared/entities/user/utils/isSystemUser.ts'
import { EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { getIdFromGraphQLId } from '#shared/graphql/utils.ts'
import { useApplicationStore } from '#shared/stores/application.ts'
import { useSessionStore } from '#shared/stores/session.ts'
import type { ObjectWithId } from '#shared/types/utils.ts'

import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import CommonAdvancedTable from '#desktop/components/CommonTable/CommonAdvancedTable.vue'
import CommonTableSkeleton from '#desktop/components/CommonTable/Skeleton/CommonTableSkeleton.vue'
import CommonTicketPriorityIndicatorIcon from '#desktop/components/CommonTicketPriorityIndicator/CommonTicketPriorityIndicatorIcon.vue'
import CommonTicketStateIndicatorIcon from '#desktop/components/CommonTicketStateIndicator/CommonTicketStateIndicatorIcon.vue'
import OrganizationPopoverWithTrigger from '#desktop/components/Organization/OrganizationPopoverWithTrigger.vue'
import UserPopoverWithTrigger from '#desktop/components/User/UserPopoverWithTrigger.vue'

import { useListTable } from '../CommonTable/composables/useListTable.ts'
import { getTicketPriorityLinkColorClasses } from '../CommonTable/utils.ts'

import { useTicketBulkEdit } from './TicketBulkEditFlyout/useTicketBulkEdit.ts'
import TicketPopoverWithTrigger from './TicketPopoverWithTrigger.vue'

import type { ListTableEmits, ListTableProps } from '../CommonTable/types.ts'

const props = defineProps<ListTableProps<TicketByList>>()

const emit = defineEmits<ListTableEmits>()

const getLink = (item: ObjectWithId) => `/tickets/${getIdFromGraphQLId(item.id)}`

const { goToItem, goToItemLinkColumn, loadMore, resort, storageKeyId } = useListTable(
  props,
  emit,
  getLink,
)

const config = toRef(useApplicationStore(), 'config')

/**
 * User can only perform one bulk update task at a time
 */
const {
  bulkEditActive,
  checkedTicketIds,
  selectAllActive,
  isBulkTaskRunning,
  bulkCount,
  bulkHasMoreItems,
} = useTicketBulkEdit()

watch(selectAllActive, (newValue) => {
  if (!newValue) {
    bulkCount.value = 0
    bulkHasMoreItems.value = false

    return
  }

  if (props.totalCount > props.maxItems) {
    bulkCount.value = props.maxItems
    bulkHasMoreItems.value = true
  } else {
    bulkCount.value = props.totalCount
    bulkHasMoreItems.value = false
  }
})

const userPopoverSlots: {
  slotName: string
  ticketAttribute: keyof TicketByList
}[] = [
  { slotName: 'column-cell-customer_id', ticketAttribute: 'customer' },
  { slotName: 'column-cell-owner_id', ticketAttribute: 'owner' },
]

const session = useSessionStore()

// The popover trigger drops its content for non-agents, so they keep the default link cell.
const ticketPopoverSlots = computed(() =>
  session.hasPermission('ticket.agent') ? ['column-cell-title', 'column-cell-number'] : [],
)

const isSystemCustomer = (item: TicketByList, ticketAttribute: keyof TicketByList) =>
  ticketAttribute === 'customer' && isSystemUser(item.customer)

// Matching the general ticket structure for the default layout column width
const columnWidths = computed(() =>
  [
    25, // State icon
    config.value.ui_ticket_priority_icons ? 25 : 0, // Priority icon
    ...Array.from({ length: props.headers.length - 1 }, () => 335),
  ].filter(Boolean),
)

const skeletonColumns = computed(() => columnWidths.value.length)
</script>

<template>
  <CommonLoader :loading="loading">
    <template #skeleton>
      <CommonTableSkeleton
        :columns="skeletonColumns"
        :has-bulk-action="bulkEditActive"
        :load-more="loadingNewPage"
        :rows="skeletonLoadingCount"
        :column-widths="columnWidths"
      />
    </template>

    <slot v-if="!loading && !items.length" name="empty-list" />

    <div v-else-if="items.length">
      <CommonAdvancedTable
        highlight-current-row
        v-model:checked-item-ids="checkedTicketIds"
        v-model:select-all-active="selectAllActive"
        :has-bulk-action="bulkEditActive"
        :disable-bulk-action="isBulkTaskRunning"
        :caption="caption"
        :entity="EnumObjectManagerObjects.Ticket"
        :headers="headers"
        :disable-relation-sorting="disableRelationSorting"
        :order-by="orderBy"
        :order-direction="orderDirection"
        :group-by="groupBy"
        :reached-scroll-top="reachedScrollTop"
        :scroll-container="scrollContainer"
        :attributes="[
          {
            name: 'priorityIcon',
            label: __('Priority icon'),
            headerPreferences: {
              noResize: true,
              hideLabel: true,
              displayWidth: 21,
              noSorting: true,
              headerClass: 'p-0!',
            },
            columnPreferences: {
              noPadding: true,
              alignContent: 'left',
            },
            dataType: 'icon',
          },
          {
            name: 'stateIcon',
            label: __('State icon'),
            headerPreferences: {
              noResize: true,
              hideLabel: true,
              displayWidth: 25,
              noSorting: true,
              headerClass: 'p-0!',
            },
            columnPreferences: {
              noPadding: true,
              alignContent: 'center',
            },
            dataType: 'icon',
          },
        ]"
        :attribute-extensions="{
          title: {
            columnPreferences: {
              link: goToItemLinkColumn,
              tooltip: (item) => (item as TicketByList).title,
            },
          },
          number: {
            label: config.ticket_hook,
            columnPreferences: {
              link: goToItemLinkColumn,
            },
          },
        }"
        :items="items"
        :total-items-count="totalCount"
        :storage-key-id="storageKeyId"
        :max-items="maxItems"
        :is-sorting="resorting"
        @load-more="loadMore"
        @click-row="goToItem"
        @sort="resort"
      >
        <template #column-cell-priorityIcon="{ item, isRowSelected }">
          <CommonTicketPriorityIndicatorIcon
            :data-priority-ui-color="(item as TicketByList).priority?.uiColor ?? undefined"
            :ui-color="(item as TicketByList).priority?.uiColor"
            with-text-color
            class="shrink-0 outline-offset-0! group-hover:text-contrast group-active:text-white group-active:dark:text-white"
            :class="{
              'text-contrast!': isRowSelected,
            }"
          />
        </template>
        <template
          v-for="{ slotName, ticketAttribute } in userPopoverSlots"
          :key="slotName"
          #[slotName]="{ item, isRowSelected, attribute }"
        >
          <CommonLabel
            v-if="isSystemCustomer(item as TicketByList, ticketAttribute)"
            class="block! shrink-0 truncate outline-offset-0! group-hover:text-contrast group-active:text-white group-active:dark:text-white"
            :class="{
              'text-contrast!': isRowSelected,
            }"
          >
            -
          </CommonLabel>
          <UserPopoverWithTrigger
            v-else
            :popover-config="{ orientation: 'autoHorizontal' }"
            :user="(item as TicketByList)[ticketAttribute] as AvatarUser"
            class="w-full outline-none!"
            no-trigger-link
          >
            <CommonLabel
              class="block! shrink-0 truncate outline-offset-0! group-hover:text-contrast group-active:text-white group-active:dark:text-white"
              :class="{
                'text-contrast!': isRowSelected,
              }"
            >
              <EntityAttributeContent
                mode="table"
                :attribute="attribute as unknown as EntityAttribute"
                :object="item"
              />
            </CommonLabel>
          </UserPopoverWithTrigger>
        </template>
        <template
          v-for="slotName in ticketPopoverSlots"
          :key="slotName"
          #[slotName]="{ item, isRowSelected, attribute }"
        >
          <TicketPopoverWithTrigger
            :popover-config="{ orientation: 'autoHorizontal', wide: true }"
            :ticket="item as TicketByList"
            with-content
            class="block! w-full text-sm group-hover:text-contrast! group-focus-visible:text-white group-active:text-white! group-active:dark:text-white!"
            :class="[
              {
                'text-contrast': isRowSelected,
              },
              getTicketPriorityLinkColorClasses((item as TicketByList).priority?.uiColor),
            ]"
            internal
            no-hover-styling
            @click.stop
            @keydown.enter.stop
          >
            <span class="block truncate">
              <EntityAttributeContent
                mode="table"
                :attribute="attribute as unknown as EntityAttribute"
                :object="item"
              />
            </span>
          </TicketPopoverWithTrigger>
        </template>
        <template #column-cell-organization_id="{ item, isRowSelected, attribute }">
          <OrganizationPopoverWithTrigger
            :popover-config="{ orientation: 'autoHorizontal' }"
            :organization="(item as TicketByList).organization!"
            class="w-full outline-none!"
            no-link
          >
            <CommonLabel
              class="block! shrink-0 truncate outline-offset-0! group-hover:text-contrast group-active:text-white group-active:dark:text-white"
              :class="{
                'text-contrast!': isRowSelected,
              }"
            >
              <EntityAttributeContent
                mode="table"
                :attribute="attribute as unknown as EntityAttribute"
                :object="item"
              />
            </CommonLabel>
          </OrganizationPopoverWithTrigger>
        </template>
        <template #column-cell-stateIcon="{ item, isRowSelected }">
          <CommonIcon
            v-if="item.aiAgentRunning"
            role="status"
            :aria-label="$t('Currently processing this ticket…')"
            class="animate-spin"
            size="tiny"
            name="check-circle-no-ai"
          />
          <CommonTicketStateIndicatorIcon
            v-else
            :data-state-color-code="(item as TicketByList).stateColorCode"
            class="shrink-0 outline-offset-0! group-hover:text-contrast group-active:text-white group-active:dark:text-white"
            :class="{
              'text-contrast!': isRowSelected,
            }"
            :color-code="(item as TicketByList).stateColorCode"
            :label="(item as TicketByList).state.name"
            :aria-labelledby="(item as TicketByList).id"
            icon-size="tiny"
          />
        </template>
      </CommonAdvancedTable>
    </div>
  </CommonLoader>
</template>
