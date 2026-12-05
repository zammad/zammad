// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useElementSize, whenever } from '@vueuse/core'
import { computed, nextTick, ref, watch, type Ref, type ShallowRef } from 'vue'

import type { Orientation, Placement, TargetElementBounds } from './types.ts'

const MARGIN = 8
const MIN_WIDTH = 448

interface Options {
  popoverElement: Readonly<ShallowRef<HTMLElement | null>>
  ownerBounds: Ref<TargetElementBounds | undefined>
  windowSize: { width: Ref<number> }
  isOpen: Ref<boolean>
  isWide: Ref<boolean>
  // Above or below the owner.
  isVertical: Ref<boolean>
  orientation: Ref<Orientation>
  // The distance the popover keeps from its owner.
  orientationOffset: Ref<number>
  placement: Ref<Placement>
}

/**
 * Limits a wide popover to the space it has next to its owner. Above or below its owner it also
 * stays in the main content, off the sidebar next to it: it is limited to that width and moves
 * back where it fits on neither side of its owner.
 */
export const useWidePopoverShift = ({
  popoverElement,
  ownerBounds,
  windowSize,
  isOpen,
  isWide,
  isVertical,
  orientation,
  orientationOffset,
  placement,
}: Options) => {
  const isEnabled = computed(() => isWide.value && isVertical.value)

  const horizontalShift = ref(0)

  const limits = ref<{ left: number; right: number }>()

  // Not before the popover had the chance to switch sides on opening.
  const isPlaced = ref(false)

  whenever(
    () => !isOpen.value,
    () => {
      horizontalShift.value = 0
      isPlaced.value = false
    },
  )

  const updateLimits = () => {
    const mainContent = document.getElementById('main-content')?.getBoundingClientRect()

    limits.value = {
      left: (mainContent?.left ?? 0) + MARGIN,
      right: (mainContent?.right ?? windowSize.width.value) - MARGIN,
    }
  }

  const updateShift = () => {
    if (!popoverElement.value || !isOpen.value) return

    const popoverRect = popoverElement.value.getBoundingClientRect()
    const left = popoverRect.left - horizontalShift.value
    const right = popoverRect.right - horizontalShift.value

    const { left: leftLimit, right: rightLimit } = limits.value ?? {
      left: 0,
      right: windowSize.width.value,
    }

    let shift = Math.min(0, rightLimit - right)

    if (left + shift < leftLimit) shift = leftLimit - left

    horizontalShift.value = shift
  }

  // No other popover is observed.
  const { width: popoverWidth } = useElementSize(() =>
    isEnabled.value ? popoverElement.value : null,
  )

  // Otherwise a resize or new content while the popover is open would leave it at the limits and
  //   the shift it opened with.
  watch(
    () => [
      windowSize.width.value,
      ownerBounds.value?.left,
      ownerBounds.value?.width,
      popoverWidth.value,
    ],
    () => {
      if (!isPlaced.value || !isEnabled.value) return

      updateLimits()
      nextTick(updateShift)
    },
  )

  // Below a usable width the popover keeps its size, so the regular overflow handling flips it.
  const getWidthNextToOwner = () => {
    const bounds = ownerBounds.value

    if (!bounds) return

    let availableWidth: number

    if (orientation.value === 'left') availableWidth = bounds.left - orientationOffset.value
    else if (orientation.value === 'right')
      availableWidth = windowSize.width.value - bounds.right - orientationOffset.value
    else if (placement.value === 'start') availableWidth = windowSize.width.value - bounds.left
    else if (placement.value === 'end') availableWidth = bounds.right
    else return

    availableWidth -= MARGIN

    if (availableWidth < MIN_WIDTH) return

    return availableWidth
  }

  const maxWidth = computed(() => {
    if (!isWide.value) return

    const widthNextToOwner = getWidthNextToOwner()

    if (!isVertical.value || !limits.value) return widthNextToOwner

    const limitsWidth = limits.value.right - limits.value.left

    return Math.min(limitsWidth, widthNextToOwner ?? limitsWidth)
  })

  // The arrow stays at the owner while the popover moves back into the main content.
  const arrowStyle = computed(() => {
    if (!isEnabled.value || !horizontalShift.value) return

    return placement.value === 'start' || placement.value === 'arrowStart'
      ? { marginLeft: `${-horizontalShift.value}px` }
      : { marginRight: `${horizontalShift.value}px` }
  })

  const measureLimits = () => {
    if (isEnabled.value) updateLimits()
  }

  // Once the popover is rendered on the side it takes.
  const place = () => {
    if (isEnabled.value) updateShift()

    isPlaced.value = true
  }

  return {
    horizontalShift,
    maxWidth,
    arrowStyle,
    measureLimits,
    place,
  }
}
