<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import {
  computed,
  markRaw,
  nextTick,
  onBeforeUnmount,
  ref,
  toRef,
  useTemplateRef,
  watch,
} from 'vue'

import CommonBadge from '#shared/components/CommonBadge/CommonBadge.vue'
import type { SelectValue } from '#shared/components/CommonSelect/types.ts'
import useValue from '#shared/components/Form/composables/useValue.ts'
import { i18n } from '#shared/i18n.ts'
import { createKeywordMatcher } from '#shared/utils/labelMatching.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonFilter from '#desktop/components/CommonFilter/CommonFilter.vue'

import FieldAgentOptionIcon from '../FieldAgent/FieldAgentOptionIcon.vue'

import FieldSelectionListEntry from './FieldSelectionListEntry.vue'

import type { SelectionListContext, SelectionListEntry, SelectionListOption } from './types.ts'
import type { FormKitNode } from '@formkit/core'

const props = defineProps<{
  context: SelectionListContext
}>()

const context = toRef(props, 'context')

const { localValue } = useValue<SelectValue[]>(context)

const selectedValues = computed<SelectValue[]>(() => localValue.value ?? [])

const selectedValueLookup = computed(() => new Set(selectedValues.value))

// Every option seen so far, so a selected entry keeps its name once the candidates change.
const knownOptions = ref<Record<string, SelectionListOption>>({})

watch(
  () => context.value.options,
  (options) => {
    options?.forEach((option) => {
      knownOptions.value[String(option.value)] = option
    })
  },
  { immediate: true },
)

const translateLabel = (label: string) =>
  context.value.noOptionsLabelTranslation ? label : i18n.t(label)

const entries = computed<SelectionListEntry[]>(() =>
  selectedValues.value.map((value) => {
    const option = knownOptions.value[String(value)]
    const label = option?.label ?? context.value.historicalOptions?.[String(value)]

    return {
      value,
      label: label ? translateLabel(label) : i18n.t('%s (unknown)', String(value)),
      icon: option?.icon,
      secondaryLabel: option?.secondaryLabel,
      user: option?.user,
    }
  }),
)

// Narrows the list only, in the browser: the filter text never reaches the form.
const filter = ref('')
const isFilterOpen = ref(false)

const closeFilter = () => {
  filter.value = ''
  isFilterOpen.value = false
}

const visibleEntries = computed(() => {
  const matchesFilter = createKeywordMatcher(filter.value, context.value.filterAttributes)

  return entries.value.filter((entry) =>
    matchesFilter({ ...knownOptions.value[String(entry.value)], ...entry }),
  )
})

const isNotSelected = (option: SelectionListOption) => !selectedValueLookup.value.has(option.value)

// A candidate reads as its row would, secondary text included, so the labels are translated here
//   and taken as they are. The options of the field itself keep their labels.
const addFieldOptions = computed<SelectionListOption[]>(() =>
  // oxlint-disable-next-line oxc/no-map-spread
  (context.value.options ?? []).filter(isNotSelected).map((option) => ({
    ...option,
    label: [translateLabel(option.label ?? ''), option.secondaryLabel].filter(Boolean).join(' '),
  })),
)

const withoutSelected = (options: SelectionListOption[]) => options.filter(isNotSelected)

const addFieldOptionIcon = markRaw(FieldAgentOptionIcon)

const addFieldId = computed(() => `${context.value.id}-add`)

const isAddFieldVisible = ref(false)

const addButton = useTemplateRef<InstanceType<typeof CommonButton>>('add-button')

const list = useTemplateRef('list')

const focusAddButton = async () => {
  await nextTick()

  ;(addButton.value?.$el as HTMLElement | undefined)?.focus()
}

// A new entry that does not match an active filter would not show up in the list.
const showAddField = () => {
  closeFilter()

  isAddFieldVisible.value = true
}

// The picks are taken over into the list only once the dropdown has closed, so the list does not
//   grow and push the open dropdown down while the admin is still picking.
//   Options the field does not know yet go with them, as a search result is gone with the add field.
const takeOverPicks = (node: FormKitNode) => {
  if (!Array.isArray(node.value)) return

  const added = (node.value as SelectValue[]).filter((pick) => !selectedValueLookup.value.has(pick))

  if (!added.length) return

  const pickedOptions = node.context?.optionValueLookup as
    | Record<string, SelectionListOption>
    | undefined

  added.forEach((pick) => {
    const option = pickedOptions?.[String(pick)]

    if (option && !knownOptions.value[String(pick)]) knownOptions.value[String(pick)] = option
  })

  localValue.value = [...selectedValues.value, ...added]
}

// The focus goes back to the button only when it left with the add field: a click elsewhere has
//   given it its own place already.
const closeAddField = async (node: FormKitNode) => {
  await node.settled

  takeOverPicks(node)

  isAddFieldVisible.value = false

  await nextTick()

  if (document.activeElement && document.activeElement !== document.body) return

  focusAddButton()
}

let addFieldNode: FormKitNode | undefined

const bindAddField = (node: FormKitNode) => {
  addFieldNode = node

  node.on('dropdown-close', () => closeAddField(node))
}

// The add field is ignored by the form, so a reset does not reach it: the picks still waiting in it
//   are dropped here, before its closing could take them over into the restored list.
const resetReceipt = context.value.node.on('reset', () => {
  addFieldNode?.input([], false)

  isAddFieldVisible.value = false
})

onBeforeUnmount(() => context.value.node.off(resetReceipt))

// Taken out of the list only: the form writes it once it is submitted.
const removeEntry = async (value: SelectValue) => {
  const index = visibleEntries.value.findIndex((entry) => entry.value === value)

  localValue.value = selectedValues.value.filter((selectedValue) => selectedValue !== value)

  await nextTick()

  // The button that had the focus is gone with its row, so it moves on to the row that took its place.
  const removeButtons = list.value?.querySelectorAll<HTMLElement>('button')

  if (!removeButtons?.length) return focusAddButton()

  removeButtons[Math.min(index, removeButtons.length - 1)].focus()
}
</script>

<template>
  <div :id="context.id" class="flex flex-col gap-2.5" :aria-describedby="context.describedBy">
    <div
      v-if="entries.length"
      class="flex flex-col gap-2.5 rounded-lg bg-blue-200 pt-3 dark:bg-gray-700"
    >
      <!-- The open filter takes the place of the heading. -->
      <CommonFilter
        v-model.trim="filter"
        v-model:open="isFilterOpen"
        :label="__('Filter selected entries')"
        :item-count="entries.length"
        class="mx-3 min-h-7"
        alternative-background
      >
        <CommonLabel :id="`${context.id}-heading`" class="text-contrast!">
          {{ $t('Selected') }}
          <CommonBadge class="leading-snug font-bold ltr:ml-1.5 rtl:mr-1.5" size="xs" rounded>
            {{ entries.length }}
          </CommonBadge>
        </CommonLabel>
      </CommonFilter>

      <!-- The padding is the list's own: its scrollbar runs along the edge of the box, thin enough
        to fit there, rather than over the remove buttons, and a long list is cut off within its
        fifth row, which shows that it scrolls. -->
      <ul
        v-if="visibleEntries.length"
        ref="list"
        class="flex max-h-38 scrollbar-thin flex-col gap-2.5 overflow-y-auto px-3 pb-3 outline-none"
        :aria-labelledby="`label-${context.id} ${context.id}-heading`"
      >
        <FieldSelectionListEntry
          v-for="entry in visibleEntries"
          :key="entry.value.toString()"
          :entry="entry"
          :remove-label="context.removeLabel"
          :disabled="context.disabled"
          @remove="removeEntry(entry.value)"
        />
      </ul>

      <CommonLabel v-else class="px-3 pb-3 text-stone-200! dark:text-neutral-500!">
        {{ $t('No results found') }}
      </CommonLabel>
    </div>

    <CommonLabel v-else size="small">
      {{ $t(context.emptyLabel) }}
    </CommonLabel>

    <template v-if="isAddFieldVisible && !context.disabled">
      <!-- Candidates come from a search when the usage gives one, and from the option list
        otherwise: the autocomplete cannot run without a query, so each source has its own field. -->
      <FormKit
        v-if="context.gqlQuery"
        :id="addFieldId"
        type="autocomplete"
        :label="$t(context.addLabel)"
        :label-sr-only="true"
        :ignore="true"
        :multiple="true"
        :value="[]"
        :auto-open-dropdown="true"
        :gql-query="context.gqlQuery"
        :additional-query-params="context.additionalQueryParams"
        :option-icon-component="addFieldOptionIcon"
        :autocomplete-options-preprocessor="withoutSelected"
        :no-options-label-translation="context.noOptionsLabelTranslation"
        @node="bindAddField"
      />
      <FormKit
        v-else
        :id="addFieldId"
        type="select"
        :label="$t(context.addLabel)"
        :label-sr-only="true"
        :ignore="true"
        :multiple="true"
        :value="[]"
        :auto-open-dropdown="true"
        :options="addFieldOptions"
        :filter-attributes="context.filterAttributes"
        :no-options-label-translation="true"
        @node="bindAddField"
      />
    </template>

    <CommonButton
      v-else-if="!context.disabled"
      ref="add-button"
      v-tooltip="$t(context.addLabel)"
      class="self-end ltr:mr-2 rtl:ml-2"
      size="medium"
      icon="plus-square-fill"
      @click="showAddField"
    />
  </div>
</template>
