<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { type UseElementBoundingReturn, onClickOutside, onKeyDown, useVModel } from '@vueuse/core'
import { useTemplateRef } from 'vue'
import {
  computed,
  type ConcreteComponent,
  nextTick,
  onUnmounted,
  ref,
  type Ref,
  toRef,
  watch,
} from 'vue'

import type { SelectOption, SelectValue } from '#shared/components/CommonSelect/types.ts'
import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import { useFocusWhenTyping } from '#shared/composables/useFocusWhenTyping.ts'
import { useOnEmitter } from '#shared/composables/useOnEmitter.ts'
import { useTrapTab } from '#shared/composables/useTrapTab.ts'
import { useTraverseOptions } from '#shared/composables/useTraverseOptions.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'
import stopEvent from '#shared/utils/events.ts'
import testFlags from '#shared/utils/testFlags.ts'

import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import { useTransitionCollapse } from '#desktop/composables/useTransitionCollapse.ts'
import { useTransitionConfig } from '#desktop/composables/useTransitionConfig.ts'

import CommonSelectItem from './CommonSelectItem.vue'
import CommonSelectLoadingRows from './CommonSelectLoadingRows.vue'
import { useAcceptSelection } from './useAcceptSelection.ts'
import { useCommonSelect } from './useCommonSelect.ts'
import { useSelectLoadMore } from './useSelectLoadMore.ts'

import type { CommonSelectInternalInstance, DropdownOptionsAction } from './types.ts'
import type { Component } from 'vue'

type ComplexSelectValue = { value: SelectValue; label: string }

type CommonSelectValue =
  | SelectValue
  | SelectValue[]
  | ComplexSelectValue
  | ComplexSelectValue[]
  | null

export interface Props {
  modelValue?: CommonSelectValue
  options: AutoCompleteOption[] | SelectOption[]
  /**
   * Do not modify local value
   */
  passive?: boolean
  multiple?: boolean
  noClose?: boolean
  noRefocus?: boolean
  owner?: string
  noOptionsLabelTranslation?: boolean
  filter?: string
  optionIconComponent?: ConcreteComponent
  /**
   * Replaces the whole option row, instead of only its icon.
   *   Must implement the `CommonSelectOptionProps` contract, defaults to `CommonSelectItem`.
   */
  optionComponent?: ConcreteComponent
  /**
   * Lays the options out as a wrapping grid, instead of a vertical list. Intended to be
   *   combined with a tile-shaped `optionComponent`, which determines the size of a single
   *   cell, and therefore the resulting number of columns. Since the tiles sit flush against
   *   the clipped dropdown edges, they should use an inset focus indicator.
   */
  gridLayout?: boolean
  initiallyEmpty?: boolean
  emptyInitialLabelText?: string
  actions?: DropdownOptionsAction[]
  isChildPage?: boolean
  isLoading?: boolean
  isTargetVisible?: boolean
  /**
   * More options can be appended to the current ones, `onLoadMore` is called for them as soon
   *   as the end of the list comes close.
   */
  hasMoreOptions?: boolean
  isLoadingMoreOptions?: boolean
  onLoadMore?: () => Promise<void>
}

const props = withDefaults(defineProps<Props>(), {
  emptyInitialLabelText: __('Start typing to search…'),
})

const emit = defineEmits<{
  'update:modelValue': [option: string | number | (string | number)[]]
  select: [option: SelectOption]
  push: [option: AutoCompleteOption]
  pop: []
  close: []
  'focus-filter-input': []
}>()

const dropdownElement = useTemplateRef('dropdown')
const listboxElement = useTemplateRef('listbox')
const localValue = useVModel(props, 'modelValue', emit)

// TODO: do we really want this initial transforming of the value, when it's null?
if (localValue.value == null && props.multiple) {
  localValue.value = []
}

const getFocusableOptions = () => {
  return Array.from<HTMLElement>(dropdownElement.value?.querySelectorAll('[tabindex="0"]') || [])
}

const showDropdown = ref(false)

let inputElementBounds: UseElementBoundingReturn
let windowHeight: Ref<number>

const hasDirectionUp = computed(() => {
  if (!inputElementBounds) return false
  return inputElementBounds.y.value > windowHeight.value / 2
})

const dropdownStyle = computed(() => {
  if (!inputElementBounds) return { top: 0, left: 0, width: 0, maxHeight: 0 }

  const style: Record<string, string> = {
    left: `${inputElementBounds.left.value}px`,
    width: `${inputElementBounds.width.value}px`,
    maxHeight: `calc(50vh - ${inputElementBounds.height.value}px)`,
  }

  if (hasDirectionUp.value) {
    style.bottom = `${windowHeight.value - inputElementBounds.top.value}px`
  } else {
    style.top = `${inputElementBounds.top.value + inputElementBounds.height.value}px`
  }

  return style
})

const { activateTabTrap, deactivateTabTrap } = useTrapTab(dropdownElement)

let lastFocusableOutsideElement: HTMLElement | null = null

const getActiveElement = () => {
  if (props.owner) {
    return document.getElementById(props.owner)
  }

  return document.activeElement as HTMLElement
}

const { instances } = useCommonSelect()

const closeDropdown = (refocusOnEscape?: boolean) => {
  deactivateTabTrap()

  showDropdown.value = false
  emit('close')

  nextTick(() => {
    if (!props.noRefocus || refocusOnEscape) lastFocusableOutsideElement?.focus()
    testFlags.set('common-select.closed')
  })
}

const openDropdown = (bounds: UseElementBoundingReturn, height: Ref<number>) => {
  inputElementBounds = bounds
  windowHeight = toRef(height)
  instances.value.forEach((instance) => {
    if (instance.isOpen.value) instance.closeDropdown()
  })
  showDropdown.value = true
  lastFocusableOutsideElement = getActiveElement()

  onClickOutside(dropdownElement, () => closeDropdown(), {
    ignore: [lastFocusableOutsideElement as unknown as HTMLElement],
  })

  requestAnimationFrame(() => {
    nextTick(() => {
      testFlags.set('common-select.opened')
    })
  })
}

// In case the dropdown is open and the layout changes, we need to update the position of the dropdown just in case.
useOnEmitter('resize-layout', () => {
  if (!showDropdown.value) return

  nextTick(() => {
    inputElementBounds?.update()
  })
})

const moveFocusToDropdown = (lastOption = false) => {
  // Focus selected or first available option.
  //   https://developer.mozilla.org/en-US/docs/Web/Accessibility/ARIA/Roles/listbox_role#keyboard_interactions
  const focusableElements = getFocusableOptions()
  if (!focusableElements?.length) return

  let focusElement = focusableElements[0]

  if (lastOption) {
    focusElement = focusableElements[focusableElements.length - 1]
  } else {
    const selected = focusableElements.find((el) => el.getAttribute('aria-selected') === 'true')
    if (selected) focusElement = selected
  }

  focusElement?.focus()
  activateTabTrap()
}

const exposedInstance: CommonSelectInternalInstance = {
  isOpen: computed(() => showDropdown.value),
  openDropdown,
  closeDropdown,
  getFocusableOptions,
  moveFocusToDropdown,
}

instances.value.add(exposedInstance)

onUnmounted(() => {
  instances.value.delete(exposedInstance)
})

defineExpose(exposedInstance)

const OptionComponent = computed<Component>(() => props.optionComponent ?? CommonSelectItem)

const { showsLoadingMore, continueAfterLastOption } = useSelectLoadMore(listboxElement, {
  optionCount: () => props.options.length,
  hasMore: () => Boolean(props.hasMoreOptions),
  isLoadingMore: () => Boolean(props.isLoadingMoreOptions),
  loadMore: () => props.onLoadMore,
})

// Another page starts at its top, also when its options are shown at once.
watch(
  () => props.isChildPage,
  () => {
    if (listboxElement.value) listboxElement.value.scrollTop = 0
  },
  { flush: 'post' },
)

// https://developer.mozilla.org/en-US/docs/Web/Accessibility/ARIA/Roles/listbox_role#keyboard_interactions
useTraverseOptions(dropdownElement, {
  // In grid layout the options are traversed along their rows, wrapping around at the end.
  direction: props.gridLayout ? 'horizontal' : 'vertical',
  // Wrapping around must not land on the actions in the header or on any footer content,
  //   they are not options.
  filterOption: (element) => !props.gridLayout || element.getAttribute('role') === 'option',
  onNext: continueAfterLastOption,
})

// - Type-ahead is recommended for all listboxes, especially those with more than seven options
useFocusWhenTyping(dropdownElement)

onKeyDown(
  'Escape',
  (event) => {
    stopEvent(event)
    closeDropdown(true)
  },
  { target: dropdownElement as Ref<EventTarget> },
)

const isCurrentValue = (value: CommonSelectValue) => {
  if (props.multiple && Array.isArray(localValue.value)) {
    return localValue.value.some((v) => {
      if (typeof v === 'object' && v !== null && 'value' in v) {
        if (typeof value === 'object' && value !== null && 'value' in value) {
          return v.value === value.value
        }

        return v.value === value
      }

      if (typeof value === 'object' && value !== null && 'value' in value) {
        return v === value.value
      }

      return v === value
    })
  }

  if (
    typeof localValue.value === 'object' &&
    localValue.value !== null &&
    'value' in localValue.value
  ) {
    if (typeof value === 'object' && value !== null && 'value' in value) {
      return localValue.value.value === value.value
    }

    return localValue.value.value === value
  }

  if (typeof value === 'object' && value !== null && 'value' in value) {
    return localValue.value === value.value
  }

  return localValue.value === value
}

const select = (option: SelectOption) => {
  if (option.disabled) return

  emit('select', option)

  if (props.passive) {
    if (!props.multiple) {
      closeDropdown()
    }
    return
  }

  if (props.multiple && Array.isArray(localValue.value)) {
    if (localValue.value.includes(option.value as never)) {
      localValue.value = localValue.value.filter((v) => v !== option.value) as never
    } else {
      localValue.value.push(option.value as never)
    }

    return
  }

  if (props.modelValue === option.value) {
    localValue.value = undefined
  } else {
    localValue.value = option.value
  }

  if (!props.multiple && !props.noClose) {
    closeDropdown()
  }
}

const hasMoreSelectableOptions = computed(
  () =>
    props.options.filter((option) => !option.disabled && !isCurrentValue(option.value)).length > 0,
)

const focusFirstOption = () => {
  const focusableElements = getFocusableOptions()
  if (!focusableElements?.length) return

  const focusElement = focusableElements[0]

  focusElement?.focus()
}

const selectAll = (focusInput = false) => {
  props.options
    .filter((option) => !option.disabled && !isCurrentValue(option.value))
    .forEach((option) => select(option))

  if (focusInput === true) {
    emit('focus-filter-input')
    return
  }

  focusFirstOption()
}

const emptyLabelText = computed(() => {
  if (!props.initiallyEmpty) return __('No results found')
  return props.filter ? __('No results found') : props.emptyInitialLabelText
})

const { transitions } = useTransitionConfig()
const { collapseEnter, collapseAfterEnter, collapseLeave } = useTransitionCollapse()

const { hasSelection, acceptSelectionAction } = useAcceptSelection(() => props.multiple, localValue)

const dropdownActions = computed(() => {
  return [
    ...(props.actions || []),
    ...(hasSelection.value
      ? [
          {
            key: 'acceptSelection',
            ...acceptSelectionAction,
            onClick: () => closeDropdown(true),
          },
        ]
      : []),
    ...(props.multiple && hasMoreSelectableOptions.value
      ? [
          {
            key: 'selectAll',
            label: __('select all options'),
            icon: 'check-all',
            onClick: selectAll,
          },
        ]
      : []),
  ]
})

const locale = useLocaleStore()

const parentPageCallback = (noFocus?: boolean) => {
  emit('pop')

  if (noFocus) return

  nextTick(() => {
    focusFirstOption()
  })
}

const goToParentPage = (noFocus?: boolean) => {
  parentPageCallback(noFocus)
}

const childPageCallback = (option?: AutoCompleteOption, noFocus?: boolean) => {
  if (option?.hasChildren) {
    emit('push', option)

    if (noFocus) return

    nextTick(() => {
      focusFirstOption()
    })
  }
}

const goToChildPage = ({ option, noFocus }: { option: AutoCompleteOption; noFocus?: boolean }) => {
  childPageCallback(option, noFocus)
}

const roundsLastOption = computed(
  () => !props.gridLayout && !hasDirectionUp.value && !showsLoadingMore.value,
)
</script>

<template>
  <slot
    :state="showDropdown"
    :open="openDropdown"
    :close="closeDropdown"
    :focus="moveFocusToDropdown"
  />
  <Teleport to="body">
    <Transition
      :name="transitions.collapse"
      :appear="isTargetVisible"
      @enter="collapseEnter"
      @after-enter="collapseAfterEnter"
      @leave="collapseLeave"
    >
      <div
        v-if="showDropdown"
        v-show="isTargetVisible"
        id="common-select"
        ref="dropdown"
        class="fixed z-50 flex min-h-9 antialiased"
        :style="dropdownStyle"
      >
        <div class="w-full" role="menu">
          <div
            class="flex h-full flex-col items-start border-x border-neutral-100 bg-neutral-50 dark:border-gray-900 dark:bg-gray-500"
            :class="{
              'rounded-t-lg border-t': hasDirectionUp,
              'rounded-b-lg border-b': !hasDirectionUp,
              // Grid cells cannot round themselves, since their position within the layout is
              //   not known upfront, therefore the container has to clip them.
              'overflow-hidden': gridLayout,
            }"
          >
            <div
              v-if="isChildPage || dropdownActions.length"
              class="flex w-full justify-between gap-2 px-2.5 py-1.5"
            >
              <CommonLabel
                v-if="isChildPage"
                class="text-blue-800! focus-visible-app-default hover:text-black! focus-visible:rounded-xs dark:text-blue-800! dark:hover:text-white!"
                :aria-label="$t('Back to previous page')"
                :prefix-icon="locale.localeData?.dir === 'rtl' ? 'chevron-right' : 'chevron-left'"
                size="small"
                role="button"
                tabindex="0"
                @click.stop="goToParentPage(true)"
                @keypress.enter.prevent.stop="goToParentPage()"
                @keypress.space.prevent.stop="goToParentPage()"
              >
                {{ $t('Back') }}
              </CommonLabel>
              <!-- A narrow dropdown cuts the actions off rather than wrapping them; the tooltip has the rest. -->
              <div v-if="dropdownActions.length" class="flex min-w-0 grow justify-end gap-2">
                <CommonLabel
                  v-for="action of dropdownActions"
                  :key="action.key"
                  v-tooltip="$t(action.label)"
                  :prefix-icon="action.icon"
                  class="min-w-0 text-blue-800! focus-visible-app-default hover:text-black! focus-visible:rounded-xs dark:text-blue-800! dark:hover:text-white!"
                  size="small"
                  role="button"
                  tabindex="0"
                  @click.stop="action.onClick(true)"
                  @keypress.enter.prevent.stop="action.onClick"
                  @keypress.space.prevent.stop="action.onClick"
                >
                  <span class="truncate">{{ $t(action.label) }}</span>
                </CommonLabel>
              </div>
            </div>
            <div
              ref="listbox"
              :aria-label="$t('Select…')"
              role="listbox"
              :aria-multiselectable="multiple"
              :aria-busy="isLoadingMoreOptions || undefined"
              tabindex="-1"
              class="w-full overflow-y-auto"
            >
              <Transition mode="out-in">
                <div v-if="options.length" role="none" :class="{ 'flex flex-wrap': gridLayout }">
                  <component
                    :is="OptionComponent"
                    v-for="option in options"
                    :key="String(option.value)"
                    :class="{
                      'first:rounded-t-lg':
                        !gridLayout &&
                        hasDirectionUp &&
                        !isChildPage &&
                        !dropdownActions.length &&
                        (!multiple || !hasMoreSelectableOptions),
                      'last:rounded-b-lg': roundsLastOption,
                    }"
                    :selected="isCurrentValue(option.value)"
                    :multiple="multiple"
                    :option="option"
                    :no-label-translate="noOptionsLabelTranslation"
                    :filter="filter"
                    :option-icon-component="optionIconComponent"
                    @select="select($event)"
                    @next="goToChildPage($event)"
                  />
                </div>

                <div v-else-if="isLoading" class="p-2.5">
                  <CommonLoader class="w-full" size="small" loading />
                </div>
                <CommonSelectItem
                  v-else-if="!options.length"
                  :option="{
                    label: emptyLabelText,
                    value: '',
                    disabled: true,
                  }"
                  no-selection-indicator
                  no-interaction
                />
              </Transition>

              <CommonSelectLoadingRows v-if="showsLoadingMore" />

              <slot name="footer" />
            </div>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>
