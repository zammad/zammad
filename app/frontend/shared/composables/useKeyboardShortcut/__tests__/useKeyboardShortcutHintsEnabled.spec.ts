// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { nextTick } from 'vue'

import { KEYBOARD_SHORTCUTS_STORAGE_KEY } from '../useKeyboardShortcutsEnabled.ts'

import { changeStoredFlag } from './support/changeStoredFlag.ts'

// A fresh module stands for a reload: the global state is built again from local storage.
const loadHints = async () => {
  vi.resetModules()

  const module = await import('../useKeyboardShortcutHintsEnabled.ts')

  return {
    key: module.KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY,
    ...module.useKeyboardShortcutHintsEnabled(),
  }
}

describe('useKeyboardShortcutHintsEnabled', () => {
  beforeEach(() => {
    localStorage.clear()
  })

  it('is off by default, without writing its key', async () => {
    const { key, isEnabled } = await loadHints()

    expect(isEnabled.value).toBe(false)
    expect(localStorage.getItem(key)).toBeNull()
  })

  it('stays on after a reload once it was switched on', async () => {
    const first = await loadHints()

    first.isEnabled.value = true
    await nextTick()

    const second = await loadHints()

    expect(second.isEnabled.value).toBe(true)
  })

  it('picks up a change from another tab', async () => {
    const { key, isEnabled } = await loadHints()

    await changeStoredFlag('true', key)

    expect(isEnabled.value).toBe(true)

    await changeStoredFlag('false', key)

    expect(isEnabled.value).toBe(false)
  })

  it('leaves the key of the shortcut switch alone', async () => {
    const { isEnabled } = await loadHints()

    isEnabled.value = true
    await nextTick()

    isEnabled.value = false
    await nextTick()

    expect(localStorage.getItem(KEYBOARD_SHORTCUTS_STORAGE_KEY)).toBeNull()
  })
})
