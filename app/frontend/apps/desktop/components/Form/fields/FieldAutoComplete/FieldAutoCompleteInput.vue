<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { useQuery } from '@vue/apollo-composable'
import { refDebounced, useDebounceFn } from '@vueuse/core'
import gql from 'graphql-tag'
import { cloneDeep, escapeRegExp, isEqual, uniqBy } from 'lodash-es'
import { useTemplateRef } from 'vue'
import { computed, markRaw, nextTick, ref, toRef, watch, type ConcreteComponent } from 'vue'

import type { SelectOption } from '#shared/components/CommonSelect/types'
import useValue from '#shared/components/Form/composables/useValue.ts'
import type {
  AutoCompleteOption,
  AutocompleteSelectValue,
} from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import useSelectOptions from '#shared/composables/useSelectOptions.ts'
import { useFormBlock } from '#shared/form/useFormBlock.ts'
import { i18n } from '#shared/i18n.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import type { ObjectLike } from '#shared/types/utils.ts'
import stopEvent from '#shared/utils/events.ts'
import { deaccent } from '#shared/utils/labelMatching.ts'

import CommonInputSearch from '#desktop/components/CommonInputSearch/CommonInputSearch.vue'
import CommonSelect from '#desktop/components/CommonSelect/CommonSelect.vue'
import { useSelectDropdown } from '#desktop/form/composables/useSelectDropdown/useSelectDropdown.ts'

import FieldAutoCompleteOptionIcon from './FieldAutoCompleteOptionIcon.vue'

import type {
  AutoCompleteProps,
  SelectOptionFunction,
  ClearFilterInputFunction,
  AutoCompleteOptionValueDictionary,
} from './types.ts'
import type { FormKitNode } from '@formkit/core'
import type { NameNode, OperationDefinitionNode, SelectionNode } from 'graphql'

interface Props {
  context: FormFieldContext<AutoCompleteProps>
}

const emit = defineEmits<{
  'search-interaction-update': [
    filter: string,
    optionValues: AutoCompleteOptionValueDictionary,
    selectOption: SelectOptionFunction,
    clearFilter: ClearFilterInputFunction,
  ]
  'keydown-filter-input': [
    event: KeyboardEvent,
    filter: string,
    optionValues: AutoCompleteOptionValueDictionary,
    selectOption: SelectOptionFunction,
    clearFilter: ClearFilterInputFunction,
  ]
  'close-select-dropdown': []
}>()

const props = defineProps<Props>()
const contextReactive = toRef(props, 'context')

const { hasValue, valueContainer, currentValue, isCurrentValue, clearValue } =
  useValue<AutocompleteSelectValue>(contextReactive)

// TODO: I think clearValue needs to wrapper for the full clear of the field (to remove some of the remembered stuff).

const localOptions = ref(props.context.options || [])

const {
  sortedOptions,
  appendedOptions,
  optionValueLookup,
  getSelectedOption,
  getSelectedOptionValue,
  getSelectedOptionLabel,
} = useSelectOptions<AutoCompleteOption[]>(localOptions, contextReactive)

watch(
  () => props.context.options,
  (options) => {
    if (!options) return

    localOptions.value = options || []
  },
)

// Remember current optionValueLookup in node context.
contextReactive.value.optionValueLookup = optionValueLookup

// Initial options prefill for non-multiple fields (multiple fields needs to be handled in
// the form updater or via options prop).
let rememberedInitialOptionFromBuilder: AutoCompleteOption | undefined
const initialOptionBuilderHandler = (rootNode: FormKitNode) => {
  if (
    hasValue.value &&
    props.context.initialOptionBuilder &&
    !getSelectedOptionLabel(currentValue.value)
  ) {
    const initialOption = props.context.initialOptionBuilder(
      rootNode?.context?.initialEntityObject as ObjectLike,
      currentValue.value,
      props.context,
    )

    if (initialOption) {
      localOptions.value.push(initialOption)

      if (rememberedInitialOptionFromBuilder) {
        const rememberedOptionValue = rememberedInitialOptionFromBuilder.value

        localOptions.value = localOptions.value.filter(
          (option) => option.value !== rememberedOptionValue,
        )
      }

      rememberedInitialOptionFromBuilder = initialOption
    }
  }
}

if (!props.context.multiple && props.context.initialOptionBuilder) {
  const rootNode = props.context.node.at('$root')

  if (rootNode) {
    initialOptionBuilderHandler(rootNode)

    rootNode?.on('reset', ({ origin }) => {
      initialOptionBuilderHandler(origin)
    })
  }
}

const input = useTemplateRef('input')
const outputElement = useTemplateRef('output')
const filterInput = useTemplateRef('filter-input')
const select = useTemplateRef('select')

const filter = ref('')

const {
  deactivateTabTrap,
  isBelowHalfScreen,
  isInputVisible,
  openSelectDropdown,
  openOrMoveFocusToDropdown,
} = useSelectDropdown(props.context, {
  input,
  output: outputElement,
  filterInput,
  dropdown: select,
})

const clearFilter = () => {
  filter.value = ''
}

const trimmedFilter = computed(() => {
  if (!props.context.stripFilter) return filter.value.trim()

  return props.context.stripFilter(filter.value.trim())
})

const debouncedFilter = refDebounced(trimmedFilter, props.context.debounceInterval ?? 400)

const AutocompleteSearchDocument = gql`
  ${props.context.gqlQuery}
`

const additionalQueryParams = () => {
  if (typeof props.context.additionalQueryParams === 'function') {
    return props.context.additionalQueryParams()
  }

  return props.context.additionalQueryParams || {}
}

const defaultFilter = computed(() => {
  // Multiselect dropdowns stay open after a selection — keep applying the
  // default filter so the recommended list re-renders, instead of collapsing
  // to just the picked chips.
  if (hasValue.value && !props.context.alwaysApplyDefaultFilter && !props.context.multiple) {
    return ''
  }
  return props.context.defaultFilter
})

const autocompleteQueryHandler = new QueryHandler(
  useQuery<Record<string, AutoCompleteOption[]>>(AutocompleteSearchDocument, {
    variables: () => ({
      input: {
        query: debouncedFilter.value || defaultFilter.value || '',
        limit: props.context.limit,
        ...additionalQueryParams(),
      },
    }),
    enabled: () => !!(debouncedFilter.value || defaultFilter.value),
    fetchPolicy: 'cache-and-network', // Show cached results immediately, then refresh from the server.
    keepPreviousResult: true, // Keep the last results shown until those of a new search arrive.
  }),
)

const autocompleteQueryResultKey = (
  (AutocompleteSearchDocument.definitions[0] as OperationDefinitionNode).selectionSet
    .selections[0] as SelectionNode & { name: NameNode }
).name.value

const autocompleteQueryResultOptions = computed<AutoCompleteOption[]>((oldValue) => {
  const resultOptions = autocompleteQueryHandler.result().value?.[autocompleteQueryResultKey] || []

  if (oldValue && isEqual(oldValue, resultOptions)) return oldValue

  return resultOptions
})

const autocompleteOptions = computed(() => cloneDeep(autocompleteQueryResultOptions.value) || [])

const {
  sortedOptions: sortedAutocompleteOptions,
  selectOption: selectAutocompleteOption,
  getSelectedOption: getSelectedAutocompleteOption,
  getSelectedOptionIcon: getSelectedAutocompleteOptionIcon,
  optionValueLookup: autocompleteOptionValueLookup,
} = useSelectOptions<AutoCompleteOption[]>(autocompleteOptions, toRef(props, 'context'))

const preprocessedAutocompleteOptions = computed(() => {
  if (!props.context.autocompleteOptionsPreprocessor) return sortedAutocompleteOptions.value

  return props.context.autocompleteOptionsPreprocessor(sortedAutocompleteOptions.value)
})

const selectOption = (option: SelectOption, focus = false) => {
  selectAutocompleteOption(option as AutoCompleteOption)

  if (!props.context.multiple) {
    localOptions.value = [option as AutoCompleteOption]
    select.value?.closeDropdown()
    return
  }

  if (!sortedOptions.value.some((elem) => elem.value === option.value)) {
    appendedOptions.value.push(option as AutoCompleteOption)
  }

  appendedOptions.value = appendedOptions.value.filter((elem) => isCurrentValue(elem.value))

  if (!focus) return

  filterInput.value?.focus()
}

const isLoading = autocompleteQueryHandler.loadingWithoutCachedResult()
// With a kept result `isLoading` stays false, so the end of a search is told by this one.
const isSearching = autocompleteQueryHandler.loading()
const isUserTyping = ref(false)

const selectNewOption = (option: SelectOption, focus = false) => {
  if (isCurrentValue(option.value)) return
  selectOption(option, focus)
}

const availableOptions = computed<AutoCompleteOption[]>((oldValue) => {
  const currentOptions =
    filter.value || defaultFilter.value
      ? preprocessedAutocompleteOptions.value
      : sortedOptions.value

  if (oldValue && isEqual(oldValue, currentOptions)) return oldValue

  // :TODO check why bug occurs when selecting by keyboard
  // Remove duplicates. Sometimes option appears twice in the list.
  // ... The problem is that it sometimes it can not be unique related to same id from different objects in one field.
  return uniqBy(currentOptions, 'value')
  // return currentOptions
})

const emitResultUpdated = () => {
  nextTick(() => {
    emit(
      'search-interaction-update',
      debouncedFilter.value,
      { ...autocompleteOptionValueLookup.value, ...optionValueLookup.value },
      selectNewOption,
      clearFilter,
    )
  })
}

// Controls state to avoid user showing no results while typing and previous search was no results.
const debouncedSetTypingFalse = useDebounceFn(() => {
  isUserTyping.value = false
}, 500)

watch(debouncedFilter, (newValue) => {
  if (newValue !== '' || defaultFilter.value) return

  emitResultUpdated()
})

watch(isSearching, (newValue, oldValue) => {
  // We need not to trigger when query was started.
  if (newValue && !oldValue) return

  emitResultUpdated()
})

const onKeydownFilterInput = (event: KeyboardEvent) => {
  nextTick(() => {
    emit(
      'keydown-filter-input',
      event,
      filter.value,
      { ...autocompleteOptionValueLookup.value, ...optionValueLookup.value },
      selectNewOption,
      clearFilter,
    )
  })
}

const availableOptionsWithMatches = computed(() => {
  // Trim and de-accent search keywords and compile them as a case-insensitive regex.
  //   Make sure to escape special regex characters!
  const filterRegex = new RegExp(escapeRegExp(deaccent(filter.value.trim())), 'i')

  return availableOptions.value.map((option) =>
    Object.assign(option, {
      // Match options via their de-accented labels.
      match: filterRegex.exec(deaccent(option.label || String(option.value))),
    }),
  )
})

const { childPage } = props.context

const isChildPageOpen = computed(() => Boolean(childPage?.isOpen.value))

// A child page which cannot be loaded closes on its own, and takes the focused element with it.
watch(
  [isChildPageOpen, () => Boolean(childPage?.isLoading.value)],
  ([isOpen], [wasOpen, wasLoading]) => {
    if (isOpen || !wasOpen || !wasLoading || !select.value?.isOpen) return

    nextTick(() => {
      if (document.activeElement && document.activeElement !== document.body) return

      select.value?.moveFocusToDropdown(false)
    })
  },
)

const showChildOptions = (option: AutoCompleteOption) => {
  if (!option.hasChildren) return

  childPage?.open(option)
}

const clearChildOptions = () => {
  childPage?.close()
}

// The child options were not found by the search term, so another one leads back to the search results.
watch(trimmedFilter, () => {
  if (isChildPageOpen.value) clearChildOptions()
})

const loadMoreChildOptions = async () => childPage?.loadMore()

const displayOptions = computed(() => {
  if (childPage && isChildPageOpen.value) return childPage.options.value
  return availableOptionsWithMatches.value
})

const suggestedOptionLabel = computed(() => {
  if (!filter.value || !availableOptionsWithMatches.value.length) return undefined

  const exactMatches = availableOptionsWithMatches.value.filter(
    (option) =>
      (option.label || option.value.toString())
        .toLowerCase()
        .indexOf(filter.value.toLowerCase()) === 0 &&
      (option.label || option.value.toString()).length > filter.value.length,
  )

  if (!exactMatches.length) return undefined

  return exactMatches[0].label || exactMatches[0].value.toString()
})

const onCloseDropdown = () => {
  clearChildOptions()
  clearFilter()
  deactivateTabTrap()
  emit('close-select-dropdown')

  props.context.node.emit('dropdown-close')
}

const foldDropdown = (event?: MouseEvent) => {
  if ((event?.target as HTMLElement)?.tagName !== 'INPUT' && select.value) {
    select.value.closeDropdown()
  }
}

defineExpose({ openSelectDropdown })

const onFocusFilterInput = () => {
  filterInput.value?.focus()
}

const handleToggleDropdown = (event: MouseEvent) => {
  if (select.value?.isOpen) return foldDropdown(event)
  openSelectDropdown()
}

const OptionIconComponent =
  props.context.optionIconComponent ?? (FieldAutoCompleteOptionIcon as ConcreteComponent)

const OptionComponent = props.context.optionComponent
  ? markRaw(props.context.optionComponent)
  : undefined

// Replaces the icon and label of the collapsed single selection, for fields whose
//   value cannot be described by `option.icon` and a label alone — e.g. an icon
//   picker, which has to render the pick from its own sprite.
const SelectedOptionComponent = props.context.selectedOptionComponent
  ? markRaw(props.context.selectedOptionComponent)
  : undefined

// The option behind the current single selection, preferring the richer search
//   result over the locally remembered one. Synthesized from the bare value as a
//   last resort, so that a stored value without a matching option still renders.
const selectedOption = computed<SelectOption | AutoCompleteOption>(
  () =>
    getSelectedAutocompleteOption(currentValue.value) ||
    getSelectedOption(currentValue.value) || {
      value: getSelectedOptionValue(currentValue.value),
      label: '',
    },
)

const handleCloseDropdown = (
  event: KeyboardEvent,
  expanded: boolean,
  closeDropdown: () => void,
) => {
  if (expanded) {
    stopEvent(event)
    closeDropdown()
  }
}

watch(filter, (newValue, oldValue) => {
  if (newValue !== oldValue) {
    isUserTyping.value = true

    if (newValue === '') {
      // Instant update if filter is empty.
      isUserTyping.value = false
    }

    debouncedSetTypingFalse()
  }
})

useFormBlock(
  contextReactive,
  useDebounceFn((event) => {
    if (select.value?.isOpen) foldDropdown(event)
    openSelectDropdown()
  }, 500),
)
</script>

<template>
  <div
    ref="input"
    class="flex h-auto min-h-10 bg-blue-200 hover:outline-1 hover:-outline-offset-1 hover:outline-blue-600 has-[output:focus,input:focus]:outline has-[output:focus,input:focus]:-outline-offset-1 has-[output:focus,input:focus]:outline-blue-800 dark:bg-gray-700 dark:hover:outline-blue-900 dark:has-[output:focus,input:focus]:outline-blue-800 formkit-alternative-background:bg-neutral-50 dark:formkit-alternative-background:bg-gray-500"
    :class="[
      context.classes.input,
      {
        'rounded-lg': !select?.isOpen,
        'rounded-t-lg': select?.isOpen && !isBelowHalfScreen,
        'rounded-b-lg': select?.isOpen && isBelowHalfScreen,
      },
    ]"
    data-test-id="field-autocomplete"
  >
    <CommonSelect
      ref="select"
      #default="{ state: expanded, close: closeDropdown }"
      :model-value="currentValue"
      :options="displayOptions"
      :multiple="context.multiple"
      :owner="context.id"
      :filter="filter"
      :option-icon-component="markRaw(OptionIconComponent)"
      :option-component="OptionComponent"
      :grid-layout="context.gridLayout"
      :empty-initial-label-text="contextReactive.emptyInitialLabelText"
      :actions="context.actions"
      :is-child-page="isChildPageOpen"
      :has-more-options="childPage?.hasMore.value"
      :is-loading-more-options="childPage?.isLoadingMore.value"
      no-options-label-translation
      :is-loading="isLoading || isUserTyping || childPage?.isLoading.value"
      :is-target-visible="isInputVisible"
      no-close
      passive
      initially-empty
      :on-load-more="loadMoreChildOptions"
      @select="selectOption"
      @push="showChildOptions"
      @pop="clearChildOptions"
      @close="onCloseDropdown"
      @focus-filter-input="onFocusFilterInput"
    >
      <output
        :id="context.id"
        ref="output"
        role="combobox"
        aria-controls="common-select"
        aria-owns="common-select"
        aria-haspopup="menu"
        :aria-expanded="expanded"
        :name="context.node.name"
        class="flex grow items-center gap-2.5 px-2.5 py-2 text-contrast focus:outline-hidden formkit-disabled:pointer-events-none"
        :aria-labelledby="`label-${context.id}`"
        :aria-disabled="context.disabled"
        :aria-describedby="context.describedBy"
        aria-autocomplete="none"
        :data-multiple="context.multiple"
        tabindex="0"
        v-bind="context.attrs"
        @keydown.escape="handleCloseDropdown($event, expanded, closeDropdown)"
        @keypress.enter.prevent="openSelectDropdown()"
        @keydown.down.prevent="openOrMoveFocusToDropdown()"
        @keydown.up.prevent="openOrMoveFocusToDropdown(true)"
        @keypress.space.prevent="openSelectDropdown()"
        @blur="context.handlers.blur"
        @click.stop="handleToggleDropdown"
      >
        <div
          v-if="hasValue && context.multiple"
          class="select-scroll-shadows flex flex-wrap gap-1.5 overflow-y-auto outline-hidden"
          :class="{
            'select-scroll-shadows--base': !context.alternativeBackground,
            'select-scroll-shadows--alt': context.alternativeBackground,
            'max-w-1/2 shrink-0': expanded,
          }"
          role="list"
        >
          <div
            v-for="selectedValue in valueContainer"
            :key="getSelectedOptionValue(selectedValue).toString()"
            class="flex items-center gap-1.5"
            role="listitem"
          >
            <div
              class="inline-flex items-center gap-1 rounded-sm bg-white px-1.5 py-0.5 text-xs/snug text-contrast dark:bg-gray-200 formkit-alternative-background:bg-neutral-100 dark:formkit-alternative-background:bg-gray-200"
            >
              <CommonIcon
                v-if="getSelectedAutocompleteOptionIcon(selectedValue)"
                :name="getSelectedAutocompleteOptionIcon(selectedValue)"
                class="shrink-0 fill-normal"
                size="xs"
                decorative
              />
              <span
                v-tooltip="
                  getSelectedOptionLabel(selectedValue) ||
                  i18n.t('%s (unknown)', getSelectedOptionValue(selectedValue).toString())
                "
                class="line-clamp-3 break-word"
              >
                {{
                  getSelectedOptionLabel(selectedValue) ||
                  i18n.t('%s (unknown)', getSelectedOptionValue(selectedValue).toString())
                }}
              </span>
              <CommonIcon
                :aria-label="i18n.t('Unselect option')"
                class="shrink-0 fill-stone-200 focus-visible-app-default hover:fill-black focus-visible:rounded-xs dark:fill-neutral-500 dark:hover:fill-white"
                name="x-lg"
                size="xs"
                role="button"
                tabindex="0"
                @click.stop="
                  selectOption(
                    getSelectedAutocompleteOption(selectedValue) ||
                      getSelectedOption(selectedValue),
                  )
                "
                @keypress.enter.prevent.stop="
                  selectOption(
                    getSelectedAutocompleteOption(selectedValue) ||
                      getSelectedOption(selectedValue),
                  )
                "
                @keypress.space.prevent.stop="
                  selectOption(
                    getSelectedAutocompleteOption(selectedValue) ||
                      getSelectedOption(selectedValue),
                  )
                "
              />
            </div>
          </div>
        </div>
        <CommonInputSearch
          v-if="expanded || !hasValue"
          ref="filter-input"
          v-model="filter"
          :class="{ 'pointer-events-none': !expanded }"
          :tabindex="!expanded ? '-1' : undefined"
          :suggestion="suggestedOptionLabel"
          :alternative-background="context.alternativeBackground"
          :placeholder="context.filterInputPlaceholder"
          @keypress.space.stop
          @keydown="onKeydownFilterInput"
        />
        <div
          v-if="!expanded"
          class="flex grow flex-wrap gap-1"
          :class="{ grow: hasValue && !context.multiple }"
          role="list"
        >
          <div
            v-if="hasValue && !context.multiple"
            class="flex items-center gap-1.5 text-sm"
            role="listitem"
          >
            <component
              :is="SelectedOptionComponent"
              v-if="SelectedOptionComponent"
              :option="selectedOption"
            />
            <template v-else>
              <CommonIcon
                v-if="getSelectedAutocompleteOptionIcon(currentValue)"
                :name="getSelectedAutocompleteOptionIcon(currentValue)"
                class="shrink-0 fill-normal"
                size="tiny"
                decorative
              />
              <span
                v-tooltip="
                  getSelectedOptionLabel(currentValue) ||
                  i18n.t('%s (unknown)', getSelectedOptionValue(currentValue).toString())
                "
                class="line-clamp-3 break-word"
              >
                {{
                  getSelectedOptionLabel(currentValue) ||
                  i18n.t('%s (unknown)', getSelectedOptionValue(currentValue).toString())
                }}
              </span>
            </template>
          </div>
        </div>
        <CommonIcon
          v-if="context.clearable && hasValue && !context.disabled"
          :aria-label="i18n.t('Clear selection')"
          class="shrink-0 fill-stone-200 focus-visible-app-default! hover:fill-black focus-visible:rounded-xs dark:fill-neutral-500 dark:hover:fill-white"
          name="x-lg"
          size="xs"
          role="button"
          tabindex="0"
          @click.stop="clearValue()"
          @keypress.enter.prevent.stop="clearValue()"
          @keypress.space.prevent.stop="clearValue()"
        />
        <CommonIcon
          class="shrink-0 fill-stone-200 dark:fill-neutral-500"
          name="chevron-down"
          size="xs"
          decorative
        />
      </output>
    </CommonSelect>
  </div>
</template>
