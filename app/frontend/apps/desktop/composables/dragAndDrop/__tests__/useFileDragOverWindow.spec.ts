// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { effectScope } from 'vue'

import { useFileDragOverWindow, useFileDragOverWindowListeners } from '../useFileDragOverWindow.ts'

type DragEventType = 'dragstart' | 'dragend' | 'dragenter' | 'dragover' | 'dragleave' | 'drop'

// jsdom has neither `DragEvent` nor `DataTransfer`.
const dispatchDragEvent = (
  type: DragEventType,
  {
    target = document.body,
    types = ['Files'],
    fileTypes = [],
    relatedTarget = null,
    claimed = false,
  }: {
    target?: EventTarget
    types?: string[]
    fileTypes?: string[]
    relatedTarget?: EventTarget | null
    claimed?: boolean
  } = {},
) => {
  const event = new Event(type, { bubbles: true, cancelable: true })
  const items = fileTypes.map((type) => ({ kind: 'file', type }))
  const dataTransfer = { types, items, dropEffect: 'copy' }

  Object.defineProperties(event, {
    dataTransfer: { value: dataTransfer },
    relatedTarget: { value: relatedTarget },
  })

  // Stands in for a drop zone that takes the file before the event reaches the window.
  if (claimed) event.preventDefault()

  target.dispatchEvent(event)

  return { event, dataTransfer }
}

describe('useFileDragOverWindow', () => {
  const { isFileDragged, draggedFileTypes, isDragFromPage } = useFileDragOverWindow()

  let scope: ReturnType<typeof effectScope>
  let child: HTMLElement

  beforeEach(() => {
    vi.useFakeTimers()

    scope = effectScope()
    scope.run(() => useFileDragOverWindowListeners())

    child = document.createElement('div')
    document.body.appendChild(child)
  })

  afterEach(() => {
    dispatchDragEvent('drop')

    scope.stop()
    child.remove()

    vi.useRealTimers()
  })

  it('reports a file dragged into the window', () => {
    expect(isFileDragged.value).toBe(false)

    dispatchDragEvent('dragenter')

    expect(isFileDragged.value).toBe(true)
  })

  it('names the types of the dragged files until the drag is over', () => {
    dispatchDragEvent('dragenter', { fileTypes: ['image/png', 'text/plain'] })

    expect(draggedFileTypes.value).toEqual(['image/png', 'text/plain'])

    dispatchDragEvent('dragover', { fileTypes: [''] })

    expect(draggedFileTypes.value).toEqual([''])

    dispatchDragEvent('drop', { target: child })

    expect(draggedFileTypes.value).toEqual([])
  })

  it('ignores a drag without a file', () => {
    dispatchDragEvent('dragenter', { types: ['text/plain'] })
    dispatchDragEvent('dragover', { types: ['text/plain'] })

    expect(isFileDragged.value).toBe(false)
  })

  it('ignores a drag that starts in the page, even when it carries a file', () => {
    dispatchDragEvent('dragstart', { target: child })
    const { event: dragenter } = dispatchDragEvent('dragenter')
    const { event: dragover } = dispatchDragEvent('dragover')

    expect(isFileDragged.value).toBe(false)
    expect(dragenter.defaultPrevented).toBe(false)
    expect(dragover.defaultPrevented).toBe(false)

    dispatchDragEvent('dragend', { target: child })
    dispatchDragEvent('dragenter')

    expect(isFileDragged.value).toBe(true)
  })

  it('reveals after a cancelled drag start in the page', () => {
    dispatchDragEvent('dragstart', { target: child, claimed: true })
    dispatchDragEvent('dragenter')
    const { event: dragover } = dispatchDragEvent('dragover')

    expect(isFileDragged.value).toBe(true)
    expect(dragover.defaultPrevented).toBe(true)
  })

  it('stays revealed while the drag crosses elements inside the window', () => {
    dispatchDragEvent('dragenter')
    dispatchDragEvent('dragenter', { target: child })
    dispatchDragEvent('dragleave', { relatedTarget: child })
    dispatchDragEvent('dragleave', { target: child, relatedTarget: document.body })

    expect(isFileDragged.value).toBe(true)
  })

  it('stays revealed when a leave inside the window has no related target', () => {
    dispatchDragEvent('dragenter')
    dispatchDragEvent('dragenter', { target: child })
    dispatchDragEvent('dragleave')
    dispatchDragEvent('dragover', { target: child })

    vi.advanceTimersByTime(100)

    expect(isFileDragged.value).toBe(true)
  })

  it('hides when the drag leaves the window', () => {
    dispatchDragEvent('dragenter')
    dispatchDragEvent('dragleave')

    expect(isFileDragged.value).toBe(true)

    vi.advanceTimersByTime(100)

    expect(isFileDragged.value).toBe(false)
  })

  it('hides on drop', () => {
    dispatchDragEvent('dragenter')
    dispatchDragEvent('drop', { target: child })

    expect(isFileDragged.value).toBe(false)
  })

  it('hides once no drag event arrives anymore', () => {
    dispatchDragEvent('dragenter')

    vi.advanceTimersByTime(900)
    dispatchDragEvent('dragover')
    vi.advanceTimersByTime(900)

    expect(isFileDragged.value).toBe(true)

    vi.advanceTimersByTime(100)

    expect(isFileDragged.value).toBe(false)
  })

  it('keeps ignoring a drag that starts in the page after it rests outside the window', () => {
    dispatchDragEvent('dragstart', { target: child })
    dispatchDragEvent('dragover')
    dispatchDragEvent('dragleave')

    vi.advanceTimersByTime(1000)

    dispatchDragEvent('dragenter')

    expect(isFileDragged.value).toBe(false)
    expect(isDragFromPage()).toBe(true)
  })

  it('forgets an internal drag whose end was missed once the pointer moves again', () => {
    dispatchDragEvent('dragstart', { target: child })
    dispatchDragEvent('dragover')

    window.dispatchEvent(new Event('pointermove'))

    expect(isDragFromPage()).toBe(false)

    dispatchDragEvent('dragenter')

    expect(isFileDragged.value).toBe(true)
  })

  it('tells a drag that starts in the page apart until it ends', () => {
    expect(isDragFromPage()).toBe(false)

    dispatchDragEvent('dragstart', { target: child })

    expect(isDragFromPage()).toBe(true)

    dispatchDragEvent('dragend', { target: child })

    expect(isDragFromPage()).toBe(false)
  })

  it('refuses a file as soon as it enters an element outside every drop zone', () => {
    const { event: dragenter, dataTransfer } = dispatchDragEvent('dragenter', { target: child })

    expect(dragenter.defaultPrevented).toBe(true)
    expect(dataTransfer.dropEffect).toBe('none')
  })

  it('keeps the browser from opening a file dropped outside every drop zone', () => {
    const { event: dragover, dataTransfer } = dispatchDragEvent('dragover')

    expect(dragover.defaultPrevented).toBe(true)
    expect(dataTransfer.dropEffect).toBe('none')

    const { event: drop } = dispatchDragEvent('drop')

    expect(drop.defaultPrevented).toBe(true)
  })

  it.each(['dragenter', 'dragover'] as const)(
    'leaves a file to the drop zone that claimed it on %s',
    (type) => {
      const { dataTransfer } = dispatchDragEvent(type, { claimed: true })

      expect(dataTransfer.dropEffect).toBe('copy')
    },
  )

  it('leaves a drag without a file alone', () => {
    const { event: dragenter } = dispatchDragEvent('dragenter', { types: ['text/plain'] })
    const { event: dragover } = dispatchDragEvent('dragover', { types: ['text/plain'] })
    const { event: drop } = dispatchDragEvent('drop', { types: ['text/plain'] })

    expect(dragenter.defaultPrevented).toBe(false)
    expect(dragover.defaultPrevented).toBe(false)
    expect(drop.defaultPrevented).toBe(false)
  })
})
