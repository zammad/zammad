// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { isKeyboardShortcutAvailable } from './keyboardShortcutCatalogue.ts'
import { useKeyboardShortcutsEnabled } from './useKeyboardShortcutsEnabled.ts'

import type { KeyboardShortcutEntry } from './types.ts'

/**
 * Whether a shortcut works for the current user right now: the shortcut switch is on, where it
 *   governs the shortcut, and the user may use it. The key handling and the hints ask this one
 *   question, so a control names a shortcut exactly when pressing it does something.
 */
export const useKeyboardShortcutUsable = () => {
  const { isEnabled } = useKeyboardShortcutsEnabled()

  return (entry: KeyboardShortcutEntry) =>
    (!entry.governedBySwitch || isEnabled.value) && isKeyboardShortcutAvailable(entry)
}
