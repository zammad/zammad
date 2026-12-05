<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import useFingerprint from '#shared/composables/useFingerprint.ts'
import type {
  UserCurrentDevicesUpdatesSubscription,
  UserCurrentDevicesUpdatesSubscriptionVariables,
  UserCurrentDeviceListQuery,
  UserDevice,
} from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n/index.ts'
import QueryHandler from '#shared/server/apollo/handler/QueryHandler.ts'

import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'
import CommonSimpleTable from '#desktop/components/CommonTable/CommonSimpleTable.vue'
import CommonTableSkeleton from '#desktop/components/CommonTable/Skeleton/CommonTableSkeleton.vue'
import type { TableSimpleHeader, TableItem } from '#desktop/components/CommonTable/types.ts'
import LayoutContent from '#desktop/components/layout/LayoutContent.vue'

import { useBreadcrumb } from '../composables/useBreadcrumb.ts'
import { useEntryDelete } from '../composables/useEntryDelete.ts'
import { usePersonalSettingTabs } from '../composables/usePersonalSettingTabs.ts'
import { useUserCurrentDeviceDeleteMutation } from '../graphql/mutations/userCurrentDeviceDelete.api.ts'
import { useUserCurrentDeviceListQuery } from '../graphql/queries/userCurrentDeviceList.api.ts'
import { UserCurrentDevicesUpdatesDocument } from '../graphql/subscriptions/userCurrentDevicesUpdates.api.ts'

const { breadcrumbItems } = useBreadcrumb()

const { fingerprint } = useFingerprint()

const deviceListQuery = new QueryHandler(useUserCurrentDeviceListQuery())
const deviceListQueryResult = deviceListQuery.result()
const deviceListQueryLoading = deviceListQuery.loadingWithoutCachedResult()

deviceListQuery.subscribeToMore<
  UserCurrentDevicesUpdatesSubscriptionVariables,
  UserCurrentDevicesUpdatesSubscription
>({
  document: UserCurrentDevicesUpdatesDocument,
  updateQuery: (_, { subscriptionData }) => {
    if (!subscriptionData.data?.userCurrentDevicesUpdates.devices) {
      return null as unknown as UserCurrentDeviceListQuery
    }

    return {
      userCurrentDeviceList: subscriptionData.data.userCurrentDevicesUpdates.devices,
    }
  },
})

const { confirmEntryDelete } = useEntryDelete(useUserCurrentDeviceDeleteMutation, {
  variables: (device: UserDevice) => ({ deviceId: device.id }),
  errorNotificationMessage: __('The device could not be deleted.'),
  successNotification: {
    id: 'device-revoked',
    message: __('Device has been revoked.'),
  },
})

const tableHeaders: TableSimpleHeader[] = [
  {
    key: 'name',
    label: __('Name'),
    truncate: true,
  },
  {
    key: 'location',
    label: __('Location'),
    truncate: true,
  },
  {
    key: 'updatedAt',
    label: __('Most recent activity'),
    type: 'timestamp',
  },
]

const tableActions: MenuItem[] = [
  {
    key: 'delete',
    label: __('Delete this device'),
    icon: 'trash3',
    show: (data) => !data?.current,
    onClick: (data) => {
      confirmEntryDelete(data as UserDevice)
    },
  },
]

const currentDevices = computed<TableItem[]>(() =>
  // oxlint-disable no-map-spread
  (deviceListQueryResult.value?.userCurrentDeviceList || []).map((device) => ({
    // We can't use the original object, since it got sealed by Apollo Client to maintain immutability.
    ...device,
    location:
      !device.location || device.location === 'unknown' ? i18n.t('Unknown') : device.location,
    current: device.fingerprint && device.fingerprint === fingerprint.value,
  })),
)

const helpText = computed(() =>
  i18n.t('All computers and browsers from which you logged in to Zammad appear here.'),
)

const { tabs, activeTab } = usePersonalSettingTabs()
</script>

<template>
  <LayoutContent
    :active-tab="activeTab"
    :tabs="tabs"
    :breadcrumb-items="breadcrumbItems"
    :help-text="helpText"
    width="narrow"
    provide-default
  >
    <CommonLoader class="w-full" :loading="deviceListQueryLoading">
      <template #skeleton>
        <CommonTableSkeleton :columns="3" :rows="5" has-actions />
      </template>

      <div class="mb-4">
        <CommonSimpleTable
          :caption="$t('Used devices')"
          :headers="tableHeaders"
          :items="currentDevices"
          :actions="tableActions"
          class="min-w-150"
          :aria-label="helpText"
        >
          <template #column-cell-name="{ item }">
            <div class="flex items-center gap-2">
              <CommonLabel v-tooltip.truncate="item.name" class="block! truncate">
                {{ item.name }}
              </CommonLabel>
              <CommonBadge v-if="item.current" variant="info" class="shrink-0">
                {{ $t('This device') }}
              </CommonBadge>
            </div>
          </template>
        </CommonSimpleTable>
      </div>
    </CommonLoader>
  </LayoutContent>
</template>
