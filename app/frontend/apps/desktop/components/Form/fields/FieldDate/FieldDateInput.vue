<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import {
  onClickOutside,
  onKeyStroke,
  useElementBounding,
  useResizeObserver,
  useWindowSize,
} from '@vueuse/core'
import { omit } from 'lodash-es'
import { computed, ref, toRef, useTemplateRef, watch } from 'vue'

import type {
  SegmentKind,
  YearWindow,
} from '#shared/components/Form/fields/FieldDate/dateFormat.ts'
import type { DateFieldContext } from '#shared/components/Form/fields/FieldDate/types.ts'
import { isDayDisabled } from '#shared/components/Form/fields/FieldDate/useCalendar.ts'
import { useDateFieldValue } from '#shared/components/Form/fields/FieldDate/useDateFieldValue.ts'
import { useDatePanel } from '#shared/components/Form/fields/FieldDate/useDatePanel.ts'
import { useSegmentedDateInput } from '#shared/components/Form/fields/FieldDate/useSegmentedDateInput.ts'
import { useTrapTab } from '#shared/composables/useTrapTab.ts'
import { EnumTextDirection } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'
import stopEvent from '#shared/utils/events.ts'

import { useAnnouncer } from '#desktop/composables/accessibility/useAnnouncer.ts'

import FieldDatePanel from './FieldDatePanel.vue'

interface Props {
  context: DateFieldContext
}

const props = defineProps<Props>()

const contextReactive = toRef(props, 'context')

const {
  bounds,
  clearValue,
  commit,
  dateFnsLocale,
  hasValue,
  is24,
  localValue,
  localeFormat,
  refreshNow,
  selectedDate,
  showWeekNumbers,
  timePicker,
} = useDateFieldValue(contextReactive)

const editable = computed(() => !contextReactive.value.disabled)

const locale = useLocaleStore()

const isRtl = computed(() => locale.localeData?.dir === EnumTextDirection.Rtl)

const inputElement = useTemplateRef<HTMLInputElement>('input')

const yearWindow = computed<YearWindow>(() => {
  const { futureOnly, pastOnly } = contextReactive.value

  if (futureOnly && !pastOnly) return 'future'
  if (pastOnly && !futureOnly) return 'past'

  return 'around'
})

const { announce } = useAnnouncer()

const segmented = useSegmentedDateInput({
  el: inputElement,
  format: localeFormat,
  editable,
  yearWindow,
  defaultTime: computed(() => contextReactive.value.defaultTime),
  // A typed day the calendar would refuse is refused as well; the time within an allowed day
  // is clamped by `commit`, like a picked one.
  isAllowed: (date) => {
    refreshNow()

    return !isDayDisabled(date, bounds.value)
  },
  onApply: (date) => {
    if (date) return commit(date)

    if (hasValue.value) localValue.value = null
  },
  onEmptied: () => announce(i18n.t('The entry was not a valid date and has been cleared.')),
})

// The time groups are named like the inputs of the time panel.
const SEGMENT_NAMES: Record<SegmentKind, string> = {
  day: __('Day'),
  month: __('Month'),
  year: __('Year'),
  hour: __('Hours'),
  minute: __('Minutes'),
  second: __('Seconds'),
  meridiem: __('AM/PM'),
}

const activeSegmentName = computed(() => {
  const kind = segmented.activeSegment.value?.kind

  return kind ? i18n.t(SEGMENT_NAMES[kind]) : undefined
})

// One text input stands for every group, so it is the spinbutton of the group being edited:
// its name ends with the group, its value is the group's one. The name is composed from
// elements rather than written into `aria-label`, so the field is still found by its label alone.
const segmentNameId = computed(() => `${contextReactive.value.id}-segment`)
const attrsLabelId = computed(() => `${contextReactive.value.id}-name`)

// A picker without a label of its own, one bound of a range say, is named by its `aria-label`.
const attrsLabel = computed(() => {
  const label = contextReactive.value.attrs?.['aria-label']

  return typeof label === 'string' && !contextReactive.value.label ? label : undefined
})

const inputAttrs = computed(() => omit(contextReactive.value.attrs, 'aria-label'))

const inputLabelledBy = computed(() => {
  const ids: string[] = []

  if (contextReactive.value.label) ids.push(`label-${contextReactive.value.id}`)
  else if (attrsLabel.value) ids.push(attrsLabelId.value)

  ids.push(segmentNameId.value)

  return ids.join(' ')
})

const activeSegmentValueText = computed(() => {
  const segment = segmented.activeSegment.value

  if (!segment) return undefined

  return segment.value === null ? i18n.t('not set') : segment.text
})

// A screen reader hears the name of the field once, on entering it. The group being edited and
// its value are announced whenever a keystroke, a paste, a click or a value written while the
// field has the focus (a clamped time, a day picked in the panel alongside) changed either.
const announceSegmentChange = <T extends unknown[]>(handler: (...args: T) => void) => {
  const announcement = () =>
    activeSegmentName.value && `${activeSegmentName.value}, ${activeSegmentValueText.value}`

  return (...args: T) => {
    const before = announcement()

    handler(...args)

    const after = announcement()
    if (segmented.focused.value && after && after !== before) announce(after)
  }
}

watch(
  selectedDate,
  announceSegmentChange((date) => segmented.setDate(date)),
  { immediate: true },
)

const isModal = ref(false)

const panelId = computed(() => `${contextReactive.value.id}-panel`)

const wrapperElement = useTemplateRef('wrapper')
const panelElement = useTemplateRef('panel')
const panelComponent = useTemplateRef('panel-content')

useTrapTab(panelElement)

const ownerBounds = useElementBounding(wrapperElement)
const panelBounds = useElementBounding(panelElement)
const { height: windowHeight, width: windowWidth } = useWindowSize()

const VIEWPORT_MARGIN = 8
const OWNER_OFFSET = 4

const opensUpwards = computed(() => ownerBounds.y.value > windowHeight.value / 2)

// In a right-to-left language the panel is anchored by its right edge, so its first frame needs
// no width of its own: that is only measured once it is shown.
const panelStyle = computed(() => {
  const ownerOffset = isRtl.value
    ? windowWidth.value - ownerBounds.right.value
    : ownerBounds.left.value

  const offset = Math.max(
    VIEWPORT_MARGIN,
    Math.min(ownerOffset, windowWidth.value - panelBounds.width.value - VIEWPORT_MARGIN),
  )

  const style: Record<string, string> = {}

  if (isRtl.value) style.right = `${offset}px`
  else style.left = `${offset}px`

  if (opensUpwards.value) {
    style.bottom = `${windowHeight.value - ownerBounds.top.value + OWNER_OFFSET}px`
  } else {
    style.top = `${ownerBounds.bottom.value + OWNER_OFFSET}px`
  }

  return style
})

// The panel shown alongside the input follows the group being edited: a time group brings up
// the time panel, a date group the calendar.
const followActiveSegment = () => {
  const kind = segmented.activeSegment.value?.kind

  if (kind) panelComponent.value?.showPanelFor(kind)
}

let stopClickOutside: (() => void) | undefined

const {
  close,
  isOpen,
  open: openPanel,
} = useDatePanel({
  input: inputElement,
  disabled: () => Boolean(contextReactive.value.disabled),
  onOpen: () => {
    refreshNow()
    ownerBounds.update()
  },
  onOpened: () => {
    if (isModal.value) panelComponent.value?.focusActive()
    else followActiveSegment()
    stopClickOutside = onClickOutside(panelElement, () => close(), {
      ignore: [wrapperElement],
    })
  },
  onClose: () => {
    stopClickOutside?.()
    stopClickOutside = undefined
  },
})

// Without `focusPanel` the input keeps the focus, so typing into the groups and picking in the
// panel can be mixed. Tab is not trapped and the panel is not modal then: the focus never enters
// the panel. A panel already shown alongside takes the focus when asked to.
const open = ({ focusPanel = true } = {}) => {
  // The blur settles a pending entry first, the focus would land on a day the commit removes.
  if (focusPanel) inputElement.value?.blur()

  isModal.value = focusPanel

  if (!isOpen.value) openPanel()
  else if (focusPanel) panelComponent.value?.focusActive()
}

watch(
  () => segmented.activeSegment.value?.kind,
  () => {
    if (isOpen.value) followActiveSegment()
  },
)

// The button closes only a panel holding the focus, one shown alongside takes the focus instead.
const toggle = () => {
  if (isOpen.value && isModal.value) close({ refocus: true })
  else open()
}

onKeyStroke(
  'Escape',
  (event) => {
    stopEvent(event)
    close({ refocus: true })
  },
  { target: panelElement },
)

const onInputKeydown = announceSegmentChange((event: KeyboardEvent) => {
  // With a modifier, Enter submits the form around the field.
  if (event.key === 'Enter' && (event.ctrlKey || event.metaKey)) return

  if (event.key === 'Escape') {
    if (!isOpen.value) return
    stopEvent(event)
    close({ refocus: true })
    return
  }

  const opensPanel =
    event.key === 'Enter' ||
    (event.key === 'ArrowDown' && event.altKey) ||
    (event.key === ' ' && !segmented.expectsSeparator())

  if (opensPanel) {
    stopEvent(event)
    open()
    return
  }

  segmented.onKeydown(event)
})

const onInputBeforeInput = announceSegmentChange(segmented.onBeforeInput)
const onInputPaste = announceSegmentChange(segmented.onPaste)

const groupsElement = useTemplateRef('groups')

const isOverGroups = (event: MouseEvent) => {
  const groups = groupsElement.value?.getBoundingClientRect()

  return !groups?.width || (event.clientX >= groups.left && event.clientX <= groups.right)
}

// The groups underneath follow the text of the input, also when it is scrolled.
const groupsShift = ref(0)

const followInputScroll = () => {
  groupsShift.value = -(inputElement.value?.scrollLeft ?? 0)
}

const groupsStyle = computed(() =>
  groupsShift.value ? { transform: `translateX(${groupsShift.value}px)` } : undefined,
)

const scrollInputTo = (offset: number) => {
  if (!inputElement.value) return

  inputElement.value.scrollLeft = offset
  followInputScroll()
}

// A field narrower than its text cuts it off, and the browser does not scroll a group selected
// by the field into view. So the group being edited is scrolled into view, and the text goes back
// to its start once the field is left.
const revealActiveGroup = () => {
  const input = inputElement.value
  const groups = groupsElement.value
  const group = groups?.children.item(segmented.activePart.value)
  const visibleWidth = groups?.parentElement?.clientWidth

  if (!input || !groups || !group || !visibleWidth) return

  const groupBox = group.getBoundingClientRect()
  const start = groupBox.left - groups.getBoundingClientRect().left
  const end = start + groupBox.width
  const offset = input.scrollLeft

  if (start < offset) scrollInputTo(start)
  else if (end > offset + visibleWidth) scrollInputTo(end - visibleWidth)
}

// A press entering the field does not reveal the group edited before: the click picks the group
// under the pointer, and a stretch selected by a drag or a double click stays where it was selected.
watch(
  [() => segmented.activePart.value, segmented.text, segmented.focused],
  (_, [, , wasFocused]) => {
    if (!segmented.focused.value) scrollInputTo(0)
    else if (wasFocused || !segmented.hasPointerDown()) revealActiveGroup()
  },
  { flush: 'post' },
)

// A stretch selected by hand keeps its place, the group edited before it is not revealed over it.
useResizeObserver(inputElement, () => {
  if (segmented.focused.value && segmented.selectsActiveGroup()) revealActiveGroup()
})

// A click shows the panel alongside the group it hit. The text ends well before the icon: a click
// in the blank part beside it starts at the first group, rather than selecting the last group
// from far away. A click on the label moves the focus into the panel, like the icon.
const onInputClick = announceSegmentChange((event: MouseEvent) => {
  if (!segmented.consumePointerDown()) {
    open()
    return
  }

  // The input took the focus, so a panel already open is no longer modal.
  if (segmented.hasManualSelection()) {
    isModal.value = false
    return
  }

  if (isOverGroups(event)) segmented.onClick()
  else segmented.selectFirst()

  // The group may have been active already, the watcher does not reveal it then.
  revealActiveGroup()
  open({ focusPanel: false })
})

// The box around the input and the icons reacts like the icon, a click beside it is no miss.
const onWrapperClick = (event: MouseEvent) => {
  if (event.target === event.currentTarget) toggle()
}

const onInputBlur = (event: FocusEvent) => {
  segmented.onBlur()
  contextReactive.value.handlers.blur(event)
}

// The panel shown alongside the input goes once the focus leaves the field for good.
const onFieldFocusout = (event: FocusEvent) => {
  const target = event.relatedTarget as Node | null

  if (target && !wrapperElement.value?.contains(target) && !panelElement.value?.contains(target)) {
    close()
  }
}

const openButtonIcon = computed(() => (timePicker.value ? 'calendar-date-time' : 'calendar-event'))

const openButtonLabel = computed(() => {
  if (hasValue.value && segmented.text.value) {
    return `${i18n.t('Change date')}, ${segmented.text.value}`
  }

  return i18n.t('Choose date')
})

const iconClasses =
  'me-2.5 shrink-0 fill-stone-200 hover:fill-black focus-visible:rounded-xs focus-visible:outline-1 focus-visible:outline-offset-1 focus-visible:outline-blue-800 dark:fill-neutral-500 dark:hover:fill-white'
</script>

<template>
  <!-- eslint-disable vuejs-accessibility/no-static-element-interactions, vuejs-accessibility/click-events-have-key-events -->
  <div
    ref="wrapper"
    class="relative flex w-full items-center"
    data-test-id="field-date"
    @click="onWrapperClick"
    @focusout="onFieldFocusout"
  >
    <!-- The layer underneath spans the content box of the input, so the text is cut off where the
      input cuts off its own. -->
    <span class="relative flex w-full min-w-0 grow">
      <!-- The groups are painted by the layer underneath, the input keeps the caret and paints the
        selection over it. The selection colors are opaque and explicit: the system ones are
        translucent on some platforms, letting the layer underneath show through, and their text
        color differs, transparent on macOS. Kerning is off in both: the layer underneath sets every
        group apart, which drops the kerning pairs between them and lets it drift from the input. The
        figures are tabular, so a changed digit does not shift the groups after it. The value keeps
        the order of its format in a right-to-left language, where the bidi algorithm would reorder
        its numbers and separators, and is aligned to the right there. -->
      <input
        :id="context.id"
        ref="input"
        :name="context.node.name"
        :class="[
          context.classes.input,
          'relative z-1 min-w-0 grow text-transparent tabular-nums caret-black [font-kerning:none] selection:bg-blue-800 selection:text-white dark:caret-white',
          { 'text-right': isRtl },
        ]"
        dir="ltr"
        type="text"
        role="spinbutton"
        autocomplete="off"
        spellcheck="false"
        :disabled="context.disabled"
        :aria-labelledby="inputLabelledBy"
        :aria-describedby="context.describedBy"
        :aria-valuemin="segmented.activeSegment.value?.min"
        :aria-valuemax="segmented.activeSegment.value?.max"
        :aria-valuenow="segmented.activeSegment.value?.valueNow"
        :aria-valuetext="activeSegmentValueText"
        inputmode="numeric"
        aria-haspopup="dialog"
        :aria-controls="isOpen ? panelId : undefined"
        v-bind="inputAttrs"
        @keydown="onInputKeydown"
        @beforeinput="onInputBeforeInput"
        @paste="onInputPaste"
        @mousedown="segmented.onMousedown"
        @click="onInputClick"
        @focus="segmented.onFocus"
        @blur="onInputBlur"
        @scroll="followInputScroll"
      />
      <!-- The trailing padding of the groups stands for the one the input scrolls over; aligned to
        the right, it lies outside the layer, so the groups end where the text of the input ends. -->
      <span
        v-if="segmented.text.value"
        class="pointer-events-none absolute inset-x-2.5 inset-y-0 flex items-center overflow-hidden"
        dir="ltr"
        aria-hidden="true"
      >
        <span
          ref="groups"
          class="flex shrink-0 pe-2.5 whitespace-pre text-contrast tabular-nums [font-kerning:none]"
          :class="{ 'ms-auto -me-2.5': isRtl }"
          :style="groupsStyle"
          data-test-id="field-date-groups"
        >
          <span
            v-for="(part, index) in segmented.displayParts.value"
            :key="index"
            :class="{ 'text-stone-200 dark:text-neutral-500': !part.filled }"
            >{{ part.text }}</span
          >
        </span>
      </span>
    </span>
    <span v-if="attrsLabel" :id="attrsLabelId" class="sr-only">{{ attrsLabel }}</span>
    <span :id="segmentNameId" class="sr-only">{{ activeSegmentName }}</span>
    <CommonIcon
      v-if="context.clearable && hasValue && !context.disabled"
      v-tooltip="$t('Clear the value')"
      :class="iconClasses"
      name="x-lg"
      size="xs"
      tabindex="0"
      role="button"
      @click.stop="clearValue()"
      @keydown.enter.exact.prevent="clearValue()"
      @keydown.space.prevent="clearValue()"
    />
    <CommonIcon
      v-tooltip="openButtonLabel"
      :class="iconClasses"
      :name="openButtonIcon"
      size="tiny"
      tabindex="0"
      role="button"
      aria-haspopup="dialog"
      :aria-expanded="isOpen"
      @click.stop="toggle()"
      @keydown.enter.exact.prevent="toggle()"
      @keydown.space.prevent="toggle()"
    />
    <Teleport to="body">
      <div
        v-if="isOpen"
        :id="panelId"
        ref="panel"
        role="dialog"
        :aria-modal="isModal || undefined"
        :aria-label="$t('Choose date')"
        class="fixed z-50 min-w-68 rounded-lg border border-neutral-100 bg-neutral-50 antialiased dark:border-gray-900 dark:bg-gray-500"
        :style="panelStyle"
        data-test-id="field-date-panel"
      >
        <FieldDatePanel
          ref="panel-content"
          :selected="selectedDate"
          :bounds="bounds"
          :with-time="timePicker"
          :default-time="context.defaultTime"
          :week-start="context.weekStart ?? 1"
          :locale="dateFnsLocale"
          :is24="is24"
          :show-week-numbers="showWeekNumbers"
          @commit="commit"
          @done="close({ refocus: true })"
        />
      </div>
    </Teleport>
  </div>
</template>
