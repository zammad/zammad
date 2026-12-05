// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { fireEvent } from '@testing-library/vue'
import { effectScope, nextTick, shallowRef } from 'vue'

import { useFileDragOverElement } from '../useFileDragOverElement.ts'

// jsdom has no `DataTransfer`.
const fileDrag = { dataTransfer: { types: ['Files'] } }

const setup = () => {
  const element = document.createElement('div')
  document.body.appendChild(element)

  const target = shallowRef<HTMLElement | null>(element)
  const scope = effectScope()
  const { isOver } = scope.run(() => useFileDragOverElement(target))!

  return { element, target, isOver, scope }
}

describe('useFileDragOverElement', () => {
  afterEach(() => {
    document.body.innerHTML = ''
  })

  it('is over while a file is dragged over the element', async () => {
    const { element, isOver, scope } = setup()

    await fireEvent.dragEnter(element, fileDrag)
    expect(isOver.value).toBe(true)

    await fireEvent.dragLeave(element, fileDrag)
    expect(isOver.value).toBe(false)

    await fireEvent.dragEnter(element, fileDrag)
    await fireEvent.drop(element, fileDrag)
    expect(isOver.value).toBe(false)

    scope.stop()
  })

  it('ignores a drag without files', async () => {
    const { element, isOver, scope } = setup()

    await fireEvent.dragEnter(element, { dataTransfer: { types: ['text/plain'] } })
    expect(isOver.value).toBe(false)

    scope.stop()
  })

  it('is no longer over once the target goes away during the drag', async () => {
    const { element, target, isOver, scope } = setup()

    await fireEvent.dragEnter(element, fileDrag)
    expect(isOver.value).toBe(true)

    target.value = null
    await nextTick()
    expect(isOver.value).toBe(false)

    target.value = element
    await nextTick()
    expect(isOver.value).toBe(false)

    scope.stop()
  })
})
