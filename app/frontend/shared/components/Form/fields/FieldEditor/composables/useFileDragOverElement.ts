// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useEventListener } from '@vueuse/core'
import { readonly, ref, toValue, watch, type MaybeRefOrGetter } from 'vue'

/**
 * Whether a file from outside is dragged over the element, for its drop zone to show the active
 *   state. Only watches: unlike `useDropZone`, it neither claims the drag nor sets the drop effect,
 *   which would take moving content inside the editor away from ProseMirror.
 */
export const useFileDragOverElement = (
  target: MaybeRefOrGetter<HTMLElement | null | undefined>,
) => {
  const isOver = ref(false)

  // The listeners go with the element, so no `dragleave` or `drop` arrives to reset the state.
  watch(
    () => toValue(target),
    (element) => {
      if (!element) isOver.value = false
    },
  )

  const isFileDrag = (event: DragEvent) => !!event.dataTransfer?.types.includes('Files')

  const onEnterOrOver = (event: DragEvent) => {
    if (isFileDrag(event)) isOver.value = true
  }

  // `dragover` repeats while the file is over the element, so it also takes back a leave that
  //   Safari reports without a related target when the cursor moves to a child.
  useEventListener(target, 'dragenter', onEnterOrOver)
  useEventListener(target, 'dragover', onEnterOrOver)

  useEventListener(target, 'dragleave', (event: DragEvent) => {
    const element = toValue(target)
    if (element && event.relatedTarget instanceof Node && element.contains(event.relatedTarget))
      return

    isOver.value = false
  })

  useEventListener(target, 'drop', () => {
    isOver.value = false
  })

  return { isOver: readonly(isOver) }
}
