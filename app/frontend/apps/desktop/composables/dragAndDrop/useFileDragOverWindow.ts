// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useEventListener, useTimeoutFn } from '@vueuse/core'
import { readonly, ref } from 'vue'

// Browsers repeat `dragover` every 350 ± 200 ms while a drag rests, except Firefox and WebKit on Linux,
//   which fire it only while the cursor moves: there the next movement reveals the zones again.
const WATCHDOG_DELAY = 1000

// Safari reports no related target on a `dragleave` inside the window either; the `dragover` on the
//   element entered follows straight away and cancels the hide.
const LEAVE_DELAY = 100

const isFileDragged = ref(false)

// A drag that starts in the page is never a file from outside, though Chrome reports a dragged
//   image as one.
let isInternalDrag = false

/**
 * Whether a file from outside the browser is dragged over the window, for every drop zone on the
 *   screen to reveal itself at once. A zone stays hidden for a drag that starts in the page, so
 *   its field asks `isDragFromPage` and leaves that drag alone as well.
 */
export const useFileDragOverWindow = () => ({
  isFileDragged: readonly(isFileDragged),
  isDragFromPage: () => isInternalDrag,
})

/**
 * Tracks a file dragged over the window and keeps a file dropped outside every drop zone from being
 *   opened by the browser in place of the app. Called once for the whole app.
 */
export const useFileDragOverWindowListeners = () => {
  const hideZones = () => {
    isFileDragged.value = false
  }

  const forgetInternalDrag = () => {
    isInternalDrag = false
  }

  // Esc and a missed `dragleave` end a drag without any event this listens to. It leaves an internal
  //   drag alone, which goes quiet as well while it is outside the window.
  const { start: armWatchdog, stop: stopWatchdog } = useTimeoutFn(hideZones, WATCHDOG_DELAY, {
    immediate: false,
  })

  const { start: hideAfterLeave, stop: cancelHideAfterLeave } = useTimeoutFn(
    hideZones,
    LEAVE_DELAY,
    { immediate: false },
  )

  const hide = () => {
    stopWatchdog()
    cancelHideAfterLeave()
    hideZones()
    forgetInternalDrag()
  }

  const reveal = () => {
    cancelHideAfterLeave()
    isFileDragged.value = true
  }

  const isExternalFileDrag = (event: DragEvent) =>
    !isInternalDrag && !!event.dataTransfer?.types.includes('Files')

  // A cancelled `dragstart` starts no drag, and no `dragend` would clear the flag.
  useEventListener(window, 'dragstart', (event) => {
    if (!event.defaultPrevented) isInternalDrag = true
  })

  useEventListener(window, 'dragend', hide)

  // No pointer event fires while a drag is in progress, so the first one after it ends clears an
  //   internal drag whose source element left the DOM before its `dragend`.
  useEventListener(window, ['pointerdown', 'pointermove'], forgetInternalDrag, { passive: true })

  useEventListener(window, 'dragenter', (event) => {
    if (!isExternalFileDrag(event)) return

    reveal()
    armWatchdog()
  })

  useEventListener(window, 'dragover', (event) => {
    armWatchdog()

    if (!isExternalFileDrag(event)) return

    reveal()

    // A drop zone that takes the file has claimed it already, the text editor included.
    if (event.defaultPrevented) return

    event.preventDefault()
    event.dataTransfer!.dropEffect = 'none'
  })

  useEventListener(window, 'dragleave', (event) => {
    // Without a related target the drag left the window rather than an element inside it.
    if (event.relatedTarget || !isExternalFileDrag(event)) return

    hideAfterLeave()
  })

  useEventListener(window, 'drop', (event) => {
    const isOutsideZone = isExternalFileDrag(event) && !event.defaultPrevented

    hide()

    if (isOutsideZone) event.preventDefault()
  })
}
