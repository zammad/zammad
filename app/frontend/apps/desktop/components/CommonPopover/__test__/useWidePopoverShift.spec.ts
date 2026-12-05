// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useWindowSize } from '@vueuse/core'
import { computed, effectScope, nextTick, ref, shallowRef } from 'vue'

import { useWidePopoverShift } from '../useWidePopoverShift.ts'

import type { Placement, TargetElementBounds } from '../types.ts'

const popoverAt = (left: number, right: number) => {
  const element = document.createElement('div')

  vi.spyOn(element, 'getBoundingClientRect').mockReturnValue(
    DOMRect.fromRect({ x: left, y: 100, width: right - left, height: 50 }),
  )

  return element
}

const mainContentAt = (left: number, right: number) => {
  const element = document.createElement('div')

  element.id = 'main-content'

  vi.spyOn(element, 'getBoundingClientRect').mockReturnValue(
    DOMRect.fromRect({ x: left, y: 0, width: right - left, height: 768 }),
  )

  document.body.append(element)
  onTestFinished(() => element.remove())
}

const setup = (popover: HTMLElement, placement: Placement = 'arrowStart') => {
  const isOpen = ref(true)
  const isVertical = ref(true)

  const scope = effectScope()

  onTestFinished(() => scope.stop())

  const shift = scope.run(() =>
    useWidePopoverShift({
      popoverElement: shallowRef(popover),
      ownerBounds: ref<TargetElementBounds>(),
      windowSize: useWindowSize(),
      isOpen,
      isWide: ref(true),
      isVertical,
      orientation: computed(() => (isVertical.value ? 'bottom' : 'right')),
      orientationOffset: ref(16),
      placement: ref(placement),
    }),
  )!

  return { ...shift, isOpen, isVertical }
}

describe('useWidePopoverShift', () => {
  it('leaves a popover inside the window where it is', () => {
    const { horizontalShift, arrowStyle, measureLimits, place } = setup(popoverAt(100, 400))

    measureLimits()
    place()

    expect(horizontalShift.value).toBe(0)
    expect(arrowStyle.value).toBeUndefined()
  })

  it('moves a popover back that reaches out of the window', () => {
    const { horizontalShift, maxWidth, measureLimits, place } = setup(
      popoverAt(window.innerWidth - 100, window.innerWidth + 100),
    )

    measureLimits()
    place()

    expect(horizontalShift.value).toBe(-108)
    expect(maxWidth.value).toBe(window.innerWidth - 16)
  })

  it('moves a popover back that reaches over the sidebar next to the main content', () => {
    mainContentAt(300, window.innerWidth)

    const { horizontalShift, maxWidth, measureLimits, place } = setup(popoverAt(250, 600))

    measureLimits()
    place()

    expect(horizontalShift.value).toBe(58)
    expect(maxWidth.value).toBe(window.innerWidth - 300 - 16)
  })

  it.each<{ placement: Placement; style: Record<string, string> }>([
    { placement: 'arrowStart', style: { marginLeft: '108px' } },
    { placement: 'arrowEnd', style: { marginRight: '-108px' } },
  ])('keeps the arrow at the owner of a moved popover ($placement)', ({ placement, style }) => {
    const { arrowStyle, measureLimits, place } = setup(
      popoverAt(window.innerWidth - 100, window.innerWidth + 100),
      placement,
    )

    measureLimits()
    place()

    expect(arrowStyle.value).toEqual(style)
  })

  it('leaves the arrow alone once the popover is no longer above or below its owner', async () => {
    const { arrowStyle, maxWidth, isVertical, measureLimits, place } = setup(
      popoverAt(window.innerWidth - 100, window.innerWidth + 100),
    )

    measureLimits()
    place()

    isVertical.value = false

    await nextTick()

    expect(arrowStyle.value).toBeUndefined()
    expect(maxWidth.value).toBeUndefined()
  })

  it('moves a popover back that gets above or below its owner only after opening', async () => {
    const { horizontalShift, isVertical, place } = setup(
      popoverAt(window.innerWidth - 100, window.innerWidth + 100),
    )

    isVertical.value = false

    place()

    expect(horizontalShift.value).toBe(0)

    const { innerWidth } = window

    onTestFinished(() => {
      window.innerWidth = innerWidth
    })

    isVertical.value = true
    window.innerWidth -= 10
    window.dispatchEvent(new Event('resize'))

    await nextTick()
    await nextTick()

    expect(horizontalShift.value).toBe(-118)
  })

  it('forgets the shift when the popover closes', async () => {
    const { horizontalShift, isOpen, measureLimits, place } = setup(
      popoverAt(window.innerWidth - 100, window.innerWidth + 100),
    )

    measureLimits()
    place()

    isOpen.value = false

    await nextTick()

    expect(horizontalShift.value).toBe(0)
  })
})
