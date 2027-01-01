<!-- Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import type { EntityAttributeProps } from '../../types.ts'
import type { EntityAttributeTimeUnit } from './attributeTimeUnitTypes.ts'

defineProps<EntityAttributeProps<EntityAttributeTimeUnit, number>>()
</script>

<template>{{ value?.toFixed(2) }}</template>
