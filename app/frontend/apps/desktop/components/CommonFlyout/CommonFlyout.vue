<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import {
  useWindowSize,
  useLocalStorage,
  useScroll,
  useActiveElement,
  useCurrentElement,
  type MaybeElementRef,
  type ComputedRefWithControl,
  type VueInstance,
} from '@vueuse/core'
import { whenever } from '@vueuse/shared'
import {
  computed,
  nextTick,
  useTemplateRef,
  onBeforeUnmount,
  onMounted,
  type Ref,
  ref,
  shallowRef,
  watch,
  toRef,
} from 'vue'
import { useRoute, useRouter } from 'vue-router'

import type { FormRef } from '#shared/components/Form/types.ts'
import { useForm } from '#shared/components/Form/useForm.ts'
import { useConfirmation } from '#shared/composables/useConfirmation.ts'
import {
  type OrderKeyHandlerConfig,
  KeyboardKey,
} from '#shared/composables/useKeyboardEventBus/types.ts'
import { useKeyboardEventBus } from '#shared/composables/useKeyboardEventBus/useKeyboardEventBus.ts'
import { useTrapTab } from '#shared/composables/useTrapTab.ts'
import { getFirstFocusableElement } from '#shared/utils/getFocusableElements.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonOverlayContainer from '#desktop/components/CommonOverlayContainer/CommonOverlayContainer.vue'
import ResizeLine from '#desktop/components/ResizeLine/ResizeLine.vue'
import { useResizeLine } from '#desktop/components/ResizeLine/useResizeLine.ts'
import { useAppBreakpoints } from '#desktop/composables/responsiveness/useAppBreakpoints.ts'
import { getRouteIdentifier } from '#desktop/composables/useOverlayContainer.ts'
import { useTransitionConfig } from '#desktop/composables/useTransitionConfig.ts'

import CommonFlyoutActionFooter from './CommonFlyoutActionFooter.vue'
import { closeFlyout } from './useFlyout.ts'

import type { ActionFooterOptions, FlyoutSizes } from './types.ts'

export interface Props {
  /**
   * Unique name which gets used to identify the flyout
   * @example 'crop-avatar'
   */
  name: string
  /**
   * If true, the given flyout resizable width will be stored in local storage
   * Stored under the key `flyout-${name}-width`
   * @example 'crop-avatar' => 'flyout-crop-avatar-width'
   */
  persistResizeWidth?: boolean
  headerTitle?: string
  size?: FlyoutSizes
  headerIcon?: string
  resizable?: boolean
  /** Keep the form mounted while a child flyout takes its place. */
  suspended?: boolean
  /** This flyout temporarily replaces another one. */
  replacement?: boolean
  showBackdrop?: boolean
  noCloseOnBackdropClick?: boolean
  noCloseOnEscape?: boolean
  hideFooter?: boolean
  form?: FormRef
  footerActionOptions?: ActionFooterOptions
  noCloseOnAction?: boolean
  /**
   * Don't focus the first element inside a Flyout after being mounted
   * if nothing is focusable, will focus the "Close" button when dismissible is active.
   */
  noAutofocus?: boolean
  fullscreen?: boolean
  /**
   * If true, no page context will be added to the name, e.g. for confirmation dialogs.
   */
  global?: boolean
  /**
   */
  escapeConfig?: Pick<OrderKeyHandlerConfig, 'beforeHandlerRuns' | 'handler'>
}

const props = withDefaults(defineProps<Props>(), {
  resizable: true,
  showBackdrop: true,
})

defineOptions({
  inheritAttrs: false,
})

const emit = defineEmits<{
  action: []
  close: [boolean?]
  activated: []
}>()

const routeIdentifier = getRouteIdentifier(useRoute())

const router = useRouter()

const onCurrentPage = computed(
  () => props.fullscreen || routeIdentifier === getRouteIdentifier(router.currentRoute.value),
)
const isActive = computed(() => onCurrentPage.value && !props.suspended)
const { transitions } = useTransitionConfig()

const overlayInstance = useTemplateRef('flyout-container')
const afterLeave = shallowRef<() => void>()
const hasReplaced = ref(false)

const finishLeave = () => afterLeave.value?.()
watch(onCurrentPage, finishLeave)
onBeforeUnmount(finishLeave)

const leaveBefore = async (change: () => Promise<void> | undefined) => {
  if (afterLeave.value) return
  if (isActive.value && transitions.value.slide) {
    await new Promise<void>((resolve) => {
      afterLeave.value = resolve
    })
  }
  try {
    await change()
  } finally {
    afterLeave.value = undefined
  }
}

const replaceWith = (open: () => Promise<void>) => {
  hasReplaced.value = true
  return leaveBefore(() => (isActive.value && overlayInstance.value ? open() : undefined))
}

const dismiss = () => {
  const closeOnOwnPage = () => closeFlyout(props.name, props.global, routeIdentifier)
  return props.replacement ? leaveBefore(closeOnOwnPage) : closeOnOwnPage()
}

defineExpose({ replaceWith, dismiss })

whenever(isActive, () => {
  emit('activated')
})

// On smaller screens the flyout behaves like a dialog: it fills the whole
// viewport (covering the sidebars), gets a small inset around the viewport,
// fully rounded corners and resizing is disabled (no multitasking in this
// mode).
const { isSmallScreen } = useAppBreakpoints()

const isFullscreen = computed(() => props.fullscreen || isSmallScreen.value)

const {
  isDirty: isFormDirty,
  isDisabled: isFormDisabled,
  formNodeId,
} = useForm(toRef(props, 'form'))

const { waitForVariantConfirmation } = useConfirmation()

const close = async (isCancel?: boolean) => {
  if (afterLeave.value) return

  // FormKit can still be committing the last keystroke when Cancel or Escape is pressed.
  await props.form?.formNode?.settled

  if (props.form && isFormDirty.value) {
    let dialogName = `flyout-unsaved-${props.name}`

    if (!props.global) {
      dialogName = `${dialogName}_${routeIdentifier}`
    }

    const confirmed = await waitForVariantConfirmation('unsaved', undefined, dialogName)

    if (!confirmed) return
  }

  emit('close', isCancel)

  await dismiss()
}

// TODO: maybe we could add a better handling in combination with a form....
const action = async () => {
  emit('action')

  if (props.noCloseOnAction) return

  await dismiss()
}

const flyoutId = `flyout-${props.name}`

const flyoutSize = { medium: 500, large: 800 }

// :TODO: seems to not be typed correctly inside the library
const flyoutContainerElement = useCurrentElement(
  overlayInstance as MaybeElementRef<VueInstance> | undefined,
)

useTrapTab(flyoutContainerElement as ComputedRefWithControl<HTMLElement>)

// Width control over flyout
let flyoutContainerWidth: Ref<number>

const gap = 16 // Gap between sidebar and flyout

const storageKeys = Object.keys(localStorage).filter((key) => key.includes('sidebar-width'))

const leftSideBarKey = storageKeys.find((key) => key.includes('left'))

const leftSidebarWidth = leftSideBarKey ? useLocalStorage(leftSideBarKey, 0) : shallowRef(0)

const { width: screenWidth } = useWindowSize()
// Calculate the viewport width minus the left sidebar width and a threshold gap
const flyoutMaxWidth = computed(() => screenWidth.value - leftSidebarWidth.value - gap)

const displayedFlyoutWidth = computed(() =>
  Math.min(flyoutContainerWidth.value, flyoutMaxWidth.value),
)

if (props.persistResizeWidth) {
  flyoutContainerWidth = useLocalStorage(`${flyoutId}-width`, flyoutSize[props.size || 'medium'])
} else {
  flyoutContainerWidth = ref(flyoutSize[props.size || 'medium'])
}

const resizeHandleInstance = useTemplateRef('resize-handle')

const resizeCallback = (valueX: number) => {
  if (valueX >= flyoutMaxWidth.value) return
  flyoutContainerWidth.value = valueX
}

// a11y keyboard navigation
const activeElement = useActiveElement()

const handleKeyStroke = (e: KeyboardEvent, adjustment: number) => {
  if (!flyoutContainerWidth.value || activeElement.value !== resizeHandleInstance.value?.resizeLine)
    return

  e.preventDefault()

  const newWidth = flyoutContainerWidth.value + adjustment

  if (newWidth >= flyoutMaxWidth.value) return

  resizeCallback(newWidth)
}

const { startResizing, isResizing } = useResizeLine(
  resizeCallback,
  resizeHandleInstance.value?.resizeLine,
  handleKeyStroke,
  {
    calculateFromRight: true,
    orientation: 'vertical',
  },
)

const resetWidth = () => {
  flyoutContainerWidth.value = flyoutSize[props.size || 'medium']
}

onMounted(async () => {
  // Prevent left sidebar to collapse with flyout
  await nextTick()

  if (!leftSideBarKey) return

  const leftSidebarWidth = useLocalStorage(leftSideBarKey, 500)

  watch(leftSidebarWidth, (newWidth, oldValue) => {
    if (newWidth + gap < screenWidth.value - flyoutContainerWidth.value) return
    resizeCallback(flyoutContainerWidth.value - (newWidth - oldValue))
  })
})

const escapeHandler = () => {
  if (props.noCloseOnEscape) return
  close()
}

const escapeConfig: OrderKeyHandlerConfig = {
  handler: () => {
    if (props.escapeConfig?.handler) props.escapeConfig.handler()
    escapeHandler()
  },
  // The same flyout can be open on several pages; each of them needs its own handler.
  key: `${flyoutId}_${routeIdentifier}`,
  beforeHandlerRuns: props.escapeConfig?.beforeHandlerRuns,
}

const { subscribeEvent, unsubscribeEvent } = useKeyboardEventBus(KeyboardKey.Escape, escapeConfig, {
  shouldSubscribe: () => isActive.value,
})

watch(isActive, (isActive) =>
  isActive ? subscribeEvent(escapeConfig) : unsubscribeEvent(escapeConfig),
)

// Style
const contentElement = useTemplateRef('content')
const headerElement = useTemplateRef('header')
const footerElement = useTemplateRef('footer')

const { arrivedState } = useScroll(contentElement)

const isContentOverflowing = ref(false)

watch(
  flyoutContainerWidth,
  async () => {
    // Watch if panel gets resized to show and hide styling based on content overflow
    await nextTick()

    if (contentElement.value?.scrollHeight && contentElement.value?.clientHeight) {
      isContentOverflowing.value =
        contentElement.value.scrollHeight > contentElement.value.clientHeight
    }
  },
  { immediate: true },
)

// Focus
onMounted(() => {
  if (props.noAutofocus || !isActive.value) return

  const firstFocusableNode =
    getFirstFocusableElement(contentElement.value) ||
    getFirstFocusableElement(footerElement.value) ||
    getFirstFocusableElement(headerElement.value)

  nextTick(() => {
    firstFocusableNode?.focus()
    firstFocusableNode?.scrollIntoView({ block: 'nearest' })
  })
})
</script>

<template>
  <Transition
    :name="transitions.slide"
    :css="!!transitions.slide"
    :appear="isActive"
    @after-leave="finishLeave"
  >
    <!--  `display:none` to prevent showing up inactive flyout for cached instance -->
    <!-- Below `lg` (1024px) the flyout switches to a dialog-like fullscreen layout, which also keeps the large size of 800px from ever being out of the viewport on initial render. -->
    <CommonOverlayContainer
      v-show="!suspended && !afterLeave"
      :id="flyoutId"
      ref="flyout-container"
      tag="aside"
      :inert="!!afterLeave || suspended"
      tabindex="-1"
      class="fixed z-40 flex max-h-dvh min-w-min flex-col border-neutral-100 bg-neutral-50 dark:border-gray-900 dark:bg-gray-500 print:static print:h-auto print:max-h-none print:border-none"
      :style="{ '--flyout-container-width': `${displayedFlyoutWidth}px` }"
      :no-close-on-backdrop-click="noCloseOnBackdropClick"
      :show-backdrop="showBackdrop && isActive"
      :class="[
        {
          'transition-all': !isResizing,
          hidden: !onCurrentPage,
          '[&.slide-enter-active]:duration-75 [&.slide-leave-active]:duration-75':
            replacement || hasReplaced,
        },
        isSmallScreen
          ? 'inset-6 w-auto overflow-hidden rounded-xl border print:inset-0'
          : 'inset-y-0 inset-e-0 w-full overflow-x-clip rounded-s-xl border-y border-s lg:w-(--flyout-container-width) print:w-full',
      ]"
      :fullscreen="isFullscreen"
      :aria-labelledby="`${flyoutId}-title`"
      @click-background="close()"
    >
      <header
        ref="header"
        class="sticky top-0 flex items-center border-b border-neutral-100 border-b-transparent bg-neutral-50 p-3 ltr:rounded-tl-xl rtl:rounded-tr-xl dark:bg-gray-500 print:static print:border-none! print:px-0"
        :class="{
          'border-b-neutral-100! dark:border-b-gray-900!':
            !arrivedState.top && isContentOverflowing,
        }"
      >
        <slot name="header">
          <CommonLabel
            v-if="headerTitle"
            :id="`${flyoutId}-title`"
            tag="h2"
            class="min-h-7 grow gap-1.5"
            size="large"
            :prefix-icon="headerIcon"
            icon-color="text-muted"
          >
            {{ $t(headerTitle) }}
          </CommonLabel>
        </slot>
        <CommonButton
          v-tooltip="$t('Close side panel')"
          class="ltr:ml-auto rtl:mr-auto print:hidden"
          variant="neutral"
          size="medium"
          icon="x-lg"
          @click="close()"
        />
      </header>

      <div
        ref="content"
        class="h-full overflow-y-scroll px-3 print:h-auto print:overflow-y-visible print:px-0"
        v-bind="$attrs"
      >
        <slot />
      </div>

      <footer
        v-if="$slots.footer || !hideFooter"
        ref="footer"
        :aria-label="$t('Side panel footer')"
        class="sticky bottom-0 border-t border-t-transparent bg-neutral-50 p-3 ltr:rounded-bl-xl rtl:rounded-br-xl dark:bg-gray-500 print:static print:border-black!"
        :class="{
          'border-t-neutral-100! dark:border-t-gray-900!':
            !arrivedState.bottom && isContentOverflowing,
        }"
      >
        <slot name="footer" v-bind="{ action, close }">
          <CommonFlyoutActionFooter
            class="print:hidden"
            v-bind="footerActionOptions"
            :form-node-id="formNodeId"
            :is-form-disabled="isFormDisabled"
            @cancel="close(true)"
            @action="action()"
          />
        </slot>
      </footer>

      <ResizeLine
        v-if="resizable"
        ref="resize-handle"
        :label="$t('Resize side panel')"
        class="absolute inset-s-px top-2 hidden h-[calc(100%-16px)] overflow-clip lg:flex ltr:-translate-x-1/2 rtl:translate-x-1/2 print:hidden"
        orientation="vertical"
        :values="{
          current: flyoutContainerWidth,
          max: flyoutMaxWidth,
        }"
        @mousedown-event="startResizing"
        @touchstart-event="startResizing"
        @dblclick-event="resetWidth()"
      />
    </CommonOverlayContainer>
  </Transition>
</template>
