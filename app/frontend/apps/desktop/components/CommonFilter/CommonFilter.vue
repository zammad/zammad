<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { onClickOutside } from '@vueuse/core'
import { computed, nextTick, ref, useTemplateRef, watch } from 'vue'

import CommonIcon from '#shared/components/CommonIcon/CommonIcon.vue'
import { useReducedMotion } from '#shared/composables/useReducedMotion.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'

const props = defineProps<{
  // Accessible name of the filter input, naming what it filters.
  label: string
  // All items the filter narrows down, not only the ones it leaves.
  itemCount: number
  // For a filter placed on a surface that has the default background already.
  alternativeBackground?: boolean
}>()

const searchText = defineModel<string>({ required: true, default: '' })
const filterFieldOpen = defineModel<boolean>('open', { default: false })

const containerElement = useTemplateRef('container')
const fieldElement = useTemplateRef('field')
const searchTextElement = useTemplateRef('search-text')
const applyButton = useTemplateRef<InstanceType<typeof CommonButton>>('apply-button')

const { hasReducedMotion } = useReducedMotion()

const MORPH_DURATION = 200

// A handful of items is overlooked at a glance, filtering them only adds a step.
const MINIMUM_ITEM_COUNT = 5

const isAvailable = computed(() => props.itemCount >= MINIMUM_ITEM_COUNT)

let runningAnimations: Animation[] = []

// Clipping is needed only while the contents swap places. It leaves room for the focus ring of the
//   button, which goes back to it while the box still shrinks.
const isMorphing = ref(false)

// The button and the open filter are the same box: it grows out of the button into the whole row
//   and shrinks back into it. Neither size is known to CSS, so both are measured around the change.
//   The open filter keeps the height of the button, so the box does not jump in height as it morphs.
watch(
  filterFieldOpen,
  async () => {
    const container = containerElement.value
    const field = fieldElement.value

    if (hasReducedMotion.value || !container || !field) return

    const from = {
      container: container.getBoundingClientRect(),
      field: field.getBoundingClientRect(),
    }

    runningAnimations.forEach((animation) => animation.cancel())

    isMorphing.value = true

    await nextTick()

    const to = {
      container: container.getBoundingClientRect(),
      field: field.getBoundingClientRect(),
    }
    const timing = { duration: MORPH_DURATION, easing: 'ease-in-out' }

    runningAnimations = [
      // Growing and shrinking by flex would override the animated size.
      field.animate(
        [
          { width: `${from.field.width}px`, height: `${from.field.height}px`, flex: 'none' },
          { width: `${to.field.width}px`, height: `${to.field.height}px`, flex: 'none' },
        ],
        timing,
      ),
      container.animate(
        [{ height: `${from.container.height}px` }, { height: `${to.container.height}px` }],
        timing,
      ),
    ]

    const animations = runningAnimations

    Promise.allSettled(animations.map((animation) => animation.finished)).then(() => {
      if (runningAnimations === animations) isMorphing.value = false
    })
  },
  { flush: 'pre' },
)

// Without its button a filter could neither be seen nor cleared, so it does not stay in effect.
watch(isAvailable, (available) => {
  if (available) return

  filterFieldOpen.value = false
  searchText.value = ''
})

const focusApplyButton = async () => {
  await nextTick()

  ;(applyButton.value?.$el as HTMLElement | undefined)?.focus()
}

const openFilterField = async () => {
  filterFieldOpen.value = true

  await nextTick()

  searchTextElement.value?.focus()
}

// The focus would be lost with the input, so it goes back to the button the filter collapses into.
const closeFilterField = () => {
  filterFieldOpen.value = false
  searchText.value = ''

  focusApplyButton()
}

const collapseWhenEmpty = () => {
  if (searchText.value !== '') return

  filterFieldOpen.value = false
}

onClickOutside(containerElement, collapseWhenEmpty)

// Leaving the filter with the keyboard collapses it as a click elsewhere does.
const onFocusOut = (event: FocusEvent) => {
  const target = event.relatedTarget as Node | null

  if (!target || containerElement.value?.contains(target)) return

  collapseWhenEmpty()
}
</script>

<template>
  <div ref="container" class="relative flex items-center gap-2" @focusout="onFocusOut">
    <!-- Out of the flow while it fades, so the filter grows over its place and shrinks off it again
      without pushing the other out of the row. -->
    <Transition
      :css="!hasReducedMotion"
      enter-from-class="opacity-0"
      enter-active-class="absolute inset-y-0 start-0 transition-opacity duration-200"
      leave-active-class="absolute inset-y-0 start-0 transition-opacity duration-100"
      leave-to-class="opacity-0"
    >
      <div
        v-if="!filterFieldOpen && $slots.default"
        class="flex min-w-0 items-center overflow-hidden whitespace-nowrap"
      >
        <slot />
      </div>
    </Transition>

    <!-- The outline color is transitioned, without one of its own it would fade in from black. -->
    <div
      v-if="isAvailable"
      ref="field"
      class="relative flex items-center rounded-lg outline-transparent motion-safe:transition-colors motion-safe:duration-200 ltr:ml-auto rtl:mr-auto"
      :class="
        filterFieldOpen
          ? [
              'h-7 grow overflow-hidden has-[input:focus]:outline-1 has-[input:focus]:outline-blue-800 has-[input:hover]:outline-1 has-[input:hover]:outline-blue-600 dark:has-[input:focus]:outline-blue-800 dark:has-[input:hover]:outline-blue-900',
              alternativeBackground
                ? 'bg-neutral-50 dark:bg-gray-500'
                : 'bg-blue-200 dark:bg-gray-700',
            ]
          : ['shrink-0', { '[clip-path:inset(-2px)]': isMorphing }]
      "
    >
      <!-- Both contents start at the left edge of the box and fade into each other while it grows
        or shrinks, so the filter icon of the button seems to stay the one of the open filter. -->
      <Transition
        :css="!hasReducedMotion"
        enter-from-class="opacity-0"
        enter-active-class="transition-opacity duration-200"
        leave-active-class="absolute inset-0 transition-opacity duration-150"
        leave-to-class="opacity-0"
      >
        <div v-if="filterFieldOpen" class="flex min-w-0 grow items-center gap-2 self-stretch px-2">
          <CommonIcon
            class="shrink-0 fill-stone-200 dark:fill-neutral-500"
            size="small"
            name="filter"
            decorative
          />
          <input
            ref="search-text"
            v-model.trim="searchText"
            :placeholder="$t('Apply filter…')"
            :aria-label="$t(label)"
            class="w-full min-w-0 bg-transparent text-sm text-contrast focus:outline-hidden"
            type="text"
            role="searchbox"
            @keydown.escape.stop="closeFilterField"
          />
          <CommonButton
            v-tooltip="$t('Clear filter')"
            class="shrink-0 hover:text-contrast hover:outline-hidden hover:outline-transparent"
            icon="x-lg"
            variant="neutral"
            @click="closeFilterField"
          />
        </div>

        <!-- The button transitions its own scale, which would override the fade. -->
        <div v-else class="flex shrink-0 items-center">
          <CommonButton ref="apply-button" prefix-icon="filter" @click="openFilterField">
            {{ $t('apply filter') }}
          </CommonButton>
        </div>
      </Transition>
    </div>
  </div>
</template>
