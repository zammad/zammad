<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, useTemplateRef } from 'vue'

import { useAbortNavigation } from '#shared/composables/useAbortNavigation.ts'

import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import LayoutContent from '#desktop/components/layout/LayoutContent.vue'
import { useOpenClassicInterface } from '#desktop/composables/useOpenClassicInterface.ts'
import { useAdminBreadcrumb } from '#desktop/pages/admin/composables/useAdminBreadcrumb.ts'
import { useAdminTabs } from '#desktop/pages/admin/composables/useAdminTabs.ts'

import AdminSettingItem from './AdminSettingItem.vue'
import { useAdminSettings } from './useAdminSettings.ts'

interface Props {
  area: string
  /**
   * The same page in the classic interface, e.g. `/#settings/branding`, for the settings this page cannot edit yet.
   */
  classicInterfaceLink: string
}

const props = defineProps<Props>()

const { breadcrumbItems } = useAdminBreadcrumb()
const { tabs, activeTab } = useAdminTabs()

const { settings, loading, error } = useAdminSettings(props.area)

const items = useTemplateRef<InstanceType<typeof AdminSettingItem>[]>('items')

const isDirty = computed(() => items.value?.some((item) => item.isDirty) ?? false)

const openClassicInterfacePage = useOpenClassicInterface()

const openClassicInterface = () => openClassicInterfacePage(props.classicInterfaceLink)

useAbortNavigation({
  shouldConfirmNavigation: () => isDirty.value,
  confirmCallback: () => items.value?.forEach((item) => item.discard()),
})
</script>

<template>
  <LayoutContent
    :tabs="tabs"
    :active-tab="activeTab"
    :breadcrumb-items="breadcrumbItems"
    width="narrow"
  >
    <CommonLoader :loading="loading" :error="error">
      <div class="mb-4 flex flex-col gap-6">
        <AdminSettingItem
          v-for="setting in settings"
          ref="items"
          :key="setting.id"
          :setting="setting"
          :classic-interface-link="classicInterfaceLink"
          @open-classic-interface="openClassicInterface"
        />
      </div>
    </CommonLoader>
  </LayoutContent>
</template>
