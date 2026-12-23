<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { omit } from 'lodash-es'
import { computed, toRef, useSlots } from 'vue'

import type { EntityName } from '#shared/entities/useEntity.ts'
import type { EnumOrderDirection } from '#shared/graphql/types.ts'
import { useSessionStore } from '#shared/stores/session.ts'

import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'
import CommonAdvancedTable from '#desktop/components/CommonTable/CommonAdvancedTable.vue'
import CommonTableSkeleton from '#desktop/components/CommonTable/Skeleton/CommonTableSkeleton.vue'
import type { TableAdvancedItem, TableAttribute } from '#desktop/components/CommonTable/types.ts'

interface Props {
  tableId: string
  caption: string
  entity: EntityName
  headers: string[]
  columnWidths?: Record<string, number>
  items: TableAdvancedItem[]
  totalCount: number
  loading: boolean
  orderBy: string
  orderDirection: EnumOrderDirection
  actions?: MenuItem[]
  scrollContainer?: HTMLElement | null
  reachedScrollTop?: boolean
}

const props = defineProps<Props>()

const emit = defineEmits<{
  sort: [column: string, direction: EnumOrderDirection]
  'load-more': []
  'click-row': [item: TableAdvancedItem]
}>()

const userId = toRef(useSessionStore(), 'userId')

const storageKeyId = computed(() => `${userId.value}-table-headers-${props.tableId}`)

const attributeExtensions = computed<Record<string, Partial<TableAttribute>>>(() =>
  Object.fromEntries(
    Object.entries(props.columnWidths || {}).map(([name, displayWidth]) => [
      name,
      { headerPreferences: { displayWidth } },
    ]),
  ),
)

const slots = useSlots()

// Cell and header slots of the page are handed through to the table.
const tableSlots = computed(() => omit(slots, ['empty-list']))

const rowClass = (item: TableAdvancedItem) => ({ 'opacity-60': item.active === false })
</script>

<template>
  <CommonLoader :loading="loading">
    <template #skeleton>
      <CommonTableSkeleton :columns="headers.length" :rows="8" has-actions />
    </template>

    <div>
      <slot v-if="!items.length" name="empty-list" />

      <CommonAdvancedTable
        v-else
        :caption="caption"
        :entity="entity"
        :headers="headers"
        :attribute-extensions="attributeExtensions"
        :items="items"
        :total-items-count="totalCount"
        :actions="actions"
        :order-by="orderBy"
        :order-direction="orderDirection"
        :storage-key-id="storageKeyId"
        :scroll-container="scrollContainer"
        :reached-scroll-top="reachedScrollTop"
        :row-class="rowClass"
        :max-items="1000"
        disable-relation-sorting
        @sort="(column, direction) => emit('sort', column, direction)"
        @load-more="emit('load-more')"
        @click-row="(item) => emit('click-row', item)"
      >
        <template v-for="(_, slotName) in tableSlots" #[slotName]="slotProps">
          <slot :name="slotName" v-bind="slotProps ?? {}" />
        </template>

        <!-- The faded row alone is not perceivable by everyone. -->
        <template #item-suffix-name="{ item }">
          <CommonBadge
            v-if="item.active === false"
            size="xs"
            variant="neutral"
            class="shrink-0 ltr:ml-2 rtl:mr-2"
          >
            {{ $t('Inactive') }}
          </CommonBadge>
        </template>
      </CommonAdvancedTable>
    </div>
  </CommonLoader>
</template>
