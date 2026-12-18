// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useEventListener } from '@vueuse/core'
import { computed, ref, toValue, watch, type MaybeRefOrGetter } from 'vue'

import type { FileDragOverElementOptions } from '../types.ts'

/**
 * Whether a file from outside is dragged over the element, for its drop zone to show the active
 *   state, or one the element does not take. Only watches: unlike `useDropZone`, it neither claims
 *   the drag nor sets the drop effect, which would take moving content inside the editor away from
 *   ProseMirror.
 */
export const useFileDragOverElement = (
  target: MaybeRefOrGetter<HTMLElement | null | undefined>,
  { accepts = () => true }: FileDragOverElementOptions = {},
) => {
  const fileOver = ref<'accepted' | 'refused' | null>(null)

  // The listeners go with the element, so no `dragleave` or `drop` arrives to reset the state.
  watch(
    () => toValue(target),
    (element) => {
      if (!element) fileOver.value = null
    },
  )

  const isFileDrag = (event: DragEvent) => !!event.dataTransfer?.types.includes('Files')

  const onEnterOrOver = (event: DragEvent) => {
    // Another drag also takes back a file drag whose end went unnoticed, as on Esc.
    if (!isFileDrag(event)) fileOver.value = null
    else fileOver.value = accepts(event) ? 'accepted' : 'refused'
  }

  // `dragover` repeats while the file is over the element, so it also takes back a leave that
  //   Safari reports without a related target when the cursor moves to a child.
  useEventListener(target, 'dragenter', onEnterOrOver)
  useEventListener(target, 'dragover', onEnterOrOver)

  useEventListener(target, 'dragleave', (event: DragEvent) => {
    const element = toValue(target)
    if (element && event.relatedTarget instanceof Node && element.contains(event.relatedTarget))
      return

    fileOver.value = null
  })

  useEventListener(target, 'drop', () => {
    fileOver.value = null
  })

  return {
    isOver: computed(() => fileOver.value === 'accepted'),
    isRefused: computed(() => fileOver.value === 'refused'),
  }
}
