// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { onTestFinished } from 'vitest'
import { effectScope } from 'vue'

import { useFileDragOverWindowListeners } from '#desktop/composables/dragAndDrop/useFileDragOverWindow.ts'

/**
 * Sets up the window listeners the app registers once, for the running test only. A drag the test
 *   left open ends with it, since its state is shared by all tests of a file.
 */
export const listenToFileDrags = () => {
  const scope = effectScope()

  scope.run(() => useFileDragOverWindowListeners())

  onTestFinished(() => {
    // jsdom has no `DragEvent`.
    window.dispatchEvent(new Event('dragend'))
    scope.stop()
  })
}
