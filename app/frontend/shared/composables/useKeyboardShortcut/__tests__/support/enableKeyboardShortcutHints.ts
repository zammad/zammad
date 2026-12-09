// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { onTestFinished } from 'vitest'

import { KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY } from '../../useKeyboardShortcutHintsEnabled.ts'

import { changeStoredFlag } from './changeStoredFlag.ts'

/**
 * Turns the shortcuts and their hints on for the current test, and the hints off after it. Call it
 *   in the test or in its `beforeEach`.
 */
export const enableKeyboardShortcutHints = async () => {
  await changeStoredFlag(null)
  await changeStoredFlag('true', KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY)

  onTestFinished(() => changeStoredFlag(null, KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY))
}
