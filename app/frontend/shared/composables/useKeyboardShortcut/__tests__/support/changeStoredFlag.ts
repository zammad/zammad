// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { nextTick } from 'vue'

import { KEYBOARD_SHORTCUTS_STORAGE_KEY } from '../../useKeyboardShortcutsEnabled.ts'

// The old view writes the key with `App.LocalStorage`, i.e. JSON-encoded and without prefix.
//   Another tab's change arrives as a storage event.
export const changeStoredFlag = async (
  value: string | null,
  key = KEYBOARD_SHORTCUTS_STORAGE_KEY,
) => {
  if (value === null) localStorage.removeItem(key)
  else localStorage.setItem(key, value)

  window.dispatchEvent(
    new StorageEvent('storage', {
      key,
      newValue: value,
      storageArea: localStorage,
    }),
  )

  await nextTick()
}
