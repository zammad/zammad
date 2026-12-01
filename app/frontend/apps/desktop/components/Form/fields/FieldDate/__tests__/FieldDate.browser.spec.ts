// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, expect, it, onTestFinished } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import { mountFormField } from '#tests/browser/utils.ts'

const mountNarrowField = async (value?: string, width = '160px') => {
  const view = await mountFormField('datetime', {
    id: 'date',
    label: 'Date',
    clearable: true,
    value,
  })

  view.container.style.width = width

  const input = page.getByLabelText('Date', { exact: true })

  await expect.element(input).toBeVisible()

  const groups = view.container.querySelector<HTMLElement>('[data-test-id="field-date-groups"]')!

  return {
    container: view.container,
    input: input.element() as HTMLInputElement,
    groups,
    visibleArea: groups.parentElement!,
  }
}

const box = (element: Element) => element.getBoundingClientRect()

const enterBackwards = async () => {
  ;(page.getByRole('button', { name: 'Clear the value' }).element() as HTMLElement).focus()
  await userEvent.keyboard('{Shift>}{Tab}{/Shift}')
}

const expectInView = (element: Element, visibleArea: Element) => {
  expect(box(element).left).toBeGreaterThanOrEqual(box(visibleArea).left - 0.5)
  expect(box(element).right).toBeLessThanOrEqual(box(visibleArea).right + 0.5)
}

describe('date field narrower than its text', () => {
  it('cuts the value off before the clear button', async () => {
    const { groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    const clearButton = page.getByRole('button', { name: 'Clear the value' }).element()

    expect(box(groups).right).toBeGreaterThan(box(visibleArea).right)
    expect(box(visibleArea).right).toBeLessThanOrEqual(box(clearButton).left)
  })

  it('cuts the placeholder off before the picker button', async () => {
    const { groups, visibleArea } = await mountNarrowField()

    const pickerButton = page.getByRole('button', { name: 'Choose date' }).element()

    expect(box(groups).right).toBeGreaterThan(box(visibleArea).right)
    expect(box(visibleArea).right).toBeLessThanOrEqual(box(pickerButton).left)
  })

  it('scrolls the group being edited into view and back to the start when left', async () => {
    const { input, groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    // Entering the field backwards selects its last group.
    await enterBackwards()

    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)

    const lastGroup = groups.lastElementChild!

    expect(box(lastGroup).left).toBeGreaterThanOrEqual(box(visibleArea).left)
    expect(box(lastGroup).right).toBeLessThanOrEqual(box(visibleArea).right + 0.5)

    // The groups underneath stay aligned with the text of the input, which paints the selection.
    expect(box(groups).left).toBeCloseTo(box(visibleArea).left - input.scrollLeft, 0)

    input.blur()

    await expect.poll(() => input.scrollLeft).toBe(0)
    expect(box(groups).left).toBeCloseTo(box(visibleArea).left, 0)
  })

  it('keeps the groups aligned when the browser scrolls the input itself', async () => {
    const { input, groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    input.scrollLeft = 20

    await expect.poll(() => box(groups).left).toBeCloseTo(box(visibleArea).left - 20, 0)
  })

  it('scrolls the group being edited into view when the field narrows', async () => {
    const { container, input, groups, visibleArea } = await mountNarrowField(
      '2026-11-30T23:59:00Z',
      '400px',
    )

    await enterBackwards()

    await expect.poll(() => input.selectionEnd).toBe(input.value.length)
    expect(input.scrollLeft).toBe(0)

    container.style.width = '160px'

    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)
    expectInView(groups.lastElementChild!, visibleArea)
  })

  it('does not scroll to the group edited before when a click enters the field', async () => {
    const { input, groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    await enterBackwards()
    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)

    input.blur()
    await expect.poll(() => input.scrollLeft).toBe(0)

    // The scroll position could leave and come back between two frames, the groups follow it
    // at once.
    const shifts: string[] = []
    const observer = new MutationObserver(() => shifts.push(groups.style.transform))

    observer.observe(groups, { attributeFilter: ['style'] })
    onTestFinished(() => observer.disconnect())

    await userEvent.click(input, { position: { x: 15, y: box(input).height / 2 } })

    await expect.poll(() => input.selectionStart).toBe(0)
    expect(shifts.filter(Boolean)).toEqual([])
    expect(input.scrollLeft).toBe(0)
    expectInView(groups.firstElementChild!, visibleArea)
  })

  it('scrolls the active group cut off by the edge into view when a click enters it', async () => {
    const { input, groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    const edge = box(visibleArea).right
    const parts = Array.from(groups.children)
    const cutIndex = parts.findIndex(
      (part) => /\d/.test(part.textContent!) && box(part).left < edge - 4 && box(part).right > edge,
    )
    const cutGroup = parts[cutIndex]
    const start = parts.slice(0, cutIndex).reduce((sum, part) => sum + part.textContent!.length, 0)
    const range = [start, start + cutGroup.textContent!.length]
    const position = { x: box(cutGroup).left + 2 - box(input).left, y: box(input).height / 2 }

    await userEvent.click(input, { position })
    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)

    input.blur()
    await expect.poll(() => input.scrollLeft).toBe(0)

    await userEvent.click(input, { position })

    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)
    expect([input.selectionStart, input.selectionEnd]).toEqual(range)
    expectInView(cutGroup, visibleArea)
  })

  it('keeps a stretch selected by a drag in view when it enters the field', async () => {
    const { input, groups, visibleArea } = await mountNarrowField('2026-11-30T23:59:00Z')

    await enterBackwards()
    await expect.poll(() => input.scrollLeft).toBeGreaterThan(0)

    input.blur()
    await expect.poll(() => input.scrollLeft).toBe(0)

    const y = box(input).height / 2

    await userEvent.dragAndDrop(input, input, {
      sourcePosition: { x: 12, y },
      targetPosition: { x: 40, y },
    })

    await expect.poll(() => input.selectionEnd).toBeGreaterThan(input.selectionStart!)
    expect(input.selectionStart).toBe(0)
    expect(input.scrollLeft).toBe(0)
    expectInView(groups.firstElementChild!, visibleArea)
  })

  it('keeps a stretch selected by a drag in view when the field narrows', async () => {
    const { container, input, groups, visibleArea } = await mountNarrowField(
      '2026-11-30T23:59:00Z',
      '400px',
    )

    await enterBackwards()
    await expect.poll(() => input.selectionEnd).toBe(input.value.length)

    input.blur()

    const y = box(input).height / 2

    await userEvent.dragAndDrop(input, input, {
      sourcePosition: { x: 12, y },
      targetPosition: { x: 40, y },
    })

    await expect.poll(() => input.selectionEnd).toBeGreaterThan(input.selectionStart!)

    const selection = [input.selectionStart, input.selectionEnd]

    container.style.width = '160px'

    await expect.poll(() => box(visibleArea).right - box(visibleArea).left).toBeLessThan(160)
    // The size is observed before the next frame is painted.
    await new Promise(requestAnimationFrame)
    await new Promise(requestAnimationFrame)

    expect([input.selectionStart, input.selectionEnd]).toEqual(selection)
    expect(input.scrollLeft).toBe(0)
    expectInView(groups.firstElementChild!, visibleArea)
  })
})
