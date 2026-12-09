// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createGlobalState, useLocalStorage } from '@vueuse/core'

// Per browser, not per account. Unlike the shortcut switch, the old desktop view does not share it,
//    so it has a key and format of its own: absent until first switched, then "true" or "false".
export const KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY = 'keyboard-shortcut-hints'

export const useKeyboardShortcutHintsEnabled = createGlobalState(() => {
  const isEnabled = useLocalStorage(KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY, false, {
    writeDefaults: false,
  })

  return { isEnabled }
})
