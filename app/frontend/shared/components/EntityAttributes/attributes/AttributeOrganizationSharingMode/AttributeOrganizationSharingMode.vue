<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import { EnumOrganizationSharingMode, type Organization } from '#shared/graphql/types.ts'

import AttributeSingleSelect from '../AttributeSingleSelect/AttributeSingleSelect.vue'

import type { EntityAttributeProps } from '../../types.ts'
import type { EntityAttributeSingleSelect } from '../AttributeSingleSelect/attributeSingleSelectTypes.ts'

const props = defineProps<EntityAttributeProps<EntityAttributeSingleSelect, string>>()

// The selection itself is shown in the edit form only.
const selectionCount = computed(() => {
  const organization = props.object as Partial<Organization> | undefined

  switch (props.value) {
    case EnumOrganizationSharingMode.PerRole:
      return organization?.sharingRoles?.totalCount
    case EnumOrganizationSharingMode.PerMember:
      return organization?.sharingMembers?.totalCount
    default:
      return undefined
  }
})
</script>

<template>
  <AttributeSingleSelect v-bind="props" />
  <template v-if="selectionCount !== undefined">{{ ` (${selectionCount})` }}</template>
</template>
