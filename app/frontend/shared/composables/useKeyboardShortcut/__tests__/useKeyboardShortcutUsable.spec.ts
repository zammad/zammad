// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { getKeyboardShortcut } from '../keyboardShortcutCatalogue.ts'
import { useKeyboardShortcutUsable } from '../useKeyboardShortcutUsable.ts'

import { changeStoredFlag } from './support/changeStoredFlag.ts'

describe('useKeyboardShortcutUsable', () => {
  beforeEach(async () => {
    await changeStoredFlag(null)
    mockApplicationConfig({ dashboard: true })
    mockPermissions(['ticket.agent'])
  })

  it('accepts a shortcut the user may use while shortcuts are on', () => {
    expect(useKeyboardShortcutUsable()(getKeyboardShortcut('dashboard'))).toBe(true)
  })

  it('rejects a shortcut the user may not use', () => {
    mockApplicationConfig({ dashboard: false })

    expect(useKeyboardShortcutUsable()(getKeyboardShortcut('dashboard'))).toBe(false)
  })

  it('rejects a shortcut of the switch while shortcuts are off', async () => {
    await changeStoredFlag('false')

    expect(useKeyboardShortcutUsable()(getKeyboardShortcut('dashboard'))).toBe(false)
  })

  it('accepts an editor shortcut while shortcuts are off', async () => {
    await changeStoredFlag('false')

    expect(useKeyboardShortcutUsable()(getKeyboardShortcut('format-bold'))).toBe(true)
  })
})
