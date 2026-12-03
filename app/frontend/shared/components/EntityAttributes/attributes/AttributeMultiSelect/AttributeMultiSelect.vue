<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed } from 'vue'

import { i18n } from '#shared/i18n.ts'

import { translateOption } from '../../utils.ts'

import type { EntityAttributeProps } from '../../types.ts'
import type { EntityAttributeMultiSelect } from './attributeMultiSelectTypes.ts'

const props = defineProps<EntityAttributeProps<EntityAttributeMultiSelect, string[]>>()

const historicalOptions = computed(() => props.attribute.dataOption.historical_options ?? {})

const isKnownOption = (key: string) => Object.hasOwn(historicalOptions.value, key)

const customSortPositions = computed(() => {
  const { customsort: customSort, options } = props.attribute.dataOption

  if (customSort !== 'on' || !Array.isArray(options)) return null

  return new Map(options.map((option, index) => [option.value, index]))
})

interface Entry {
  key: string
  label: string
  sortLabel: string
}

// A value without a known option goes last, the overview sorting does not rank by it.
const compareByLabel = (a: Entry, b: Entry) =>
  Number(!isKnownOption(a.key)) - Number(!isKnownOption(b.key)) ||
  a.sortLabel.localeCompare(b.sortLabel, i18n.locale())

const compareByPosition = (positions: Map<string, number>) => (a: Entry, b: Entry) =>
  (positions.get(a.key) ?? Number.MAX_SAFE_INTEGER) -
    (positions.get(b.key) ?? Number.MAX_SAFE_INTEGER) || compareByLabel(a, b)

const treeSelectEntries = computed(() =>
  props.value
    .map((key) => {
      const path = key.split('::').map((option) => translateOption(props.attribute, option))

      return { key, label: path.join(' › '), sortLabel: path.join('::') }
    })
    .sort(compareByLabel),
)

const selectEntries = computed(() => {
  const positions = customSortPositions.value

  return props.value
    .map((key) => {
      const label = translateOption(
        props.attribute,
        isKnownOption(key) ? historicalOptions.value[key] : key,
      )

      return { key, label, sortLabel: label }
    })
    .sort(positions ? compareByPosition(positions) : compareByLabel)
})

const body = computed(() =>
  (props.attribute.dataType === 'multi_tree_select' ? treeSelectEntries.value : selectEntries.value)
    .map(({ label }) => label)
    .join(', '),
)
</script>

<template>
  {{ body }}
</template>
