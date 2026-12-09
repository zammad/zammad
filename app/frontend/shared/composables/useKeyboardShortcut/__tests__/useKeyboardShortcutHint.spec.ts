// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { nextTick, ref } from 'vue'

import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { useKeyboardShortcutHint, useKeyboardShortcutHints } from '../useKeyboardShortcutHint.ts'
import {
  KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY,
  useKeyboardShortcutHintsEnabled,
} from '../useKeyboardShortcutHintsEnabled.ts'

import { changeStoredFlag } from './support/changeStoredFlag.ts'
import { enableKeyboardShortcutHints } from './support/enableKeyboardShortcutHints.ts'

import type { KeyboardShortcutKey } from '../types.ts'

const { platform } = vi.hoisted(() => ({ platform: { isMac: false } }))

vi.mock('#shared/utils/browser.ts', () => ({ isMac: () => platform.isMac }))

describe('useKeyboardShortcutHint', () => {
  beforeEach(async () => {
    platform.isMac = false
    await changeStoredFlag(null)
    await changeStoredFlag(null, KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY)
    mockApplicationConfig({ dashboard: true })
    mockPermissions(['ticket.agent'])
  })

  describe('attribute', () => {
    it.each([
      ['macOS', true, 'Meta+B'],
      ['Windows and Linux', false, 'Control+B'],
    ])('names the keys of the platform on %s', (_, isMac, value) => {
      platform.isMac = isMac

      expect(useKeyboardShortcutHint('format-bold').attribute.value).toBe(value)
    })

    it('writes the keys the cheat sheet shows, not every binding', () => {
      platform.isMac = true

      expect(useKeyboardShortcutHint('submit-form').attribute.value).toBe('Meta+Enter')
    })

    it('writes a typed sequence as one shortcut per character', () => {
      expect(useKeyboardShortcutHint('insert-user-mention').attribute.value).toBe('@ @')
    })

    it('has no value without a key', () => {
      expect(useKeyboardShortcutHint(undefined).attribute.value).toBeUndefined()
    })

    it('has no value for a shortcut the user cannot use', async () => {
      const { attribute } = useKeyboardShortcutHint('dashboard')

      expect(attribute.value).toBe('H')

      mockApplicationConfig({ dashboard: false })
      await nextTick()

      expect(attribute.value).toBeUndefined()

      mockApplicationConfig({ dashboard: true })
      mockPermissions(['ticket.customer'])
      await nextTick()

      expect(attribute.value).toBeUndefined()
    })

    it('has no value for a shortcut of the switch while shortcuts are off', async () => {
      const { attribute } = useKeyboardShortcutHint('open-note-box')

      expect(attribute.value).toBe('X')

      await changeStoredFlag('false')

      expect(attribute.value).toBeUndefined()

      await changeStoredFlag(null)

      expect(attribute.value).toBe('X')
    })

    it('keeps the value of an editor shortcut while shortcuts are off', async () => {
      await changeStoredFlag('false')

      expect(useKeyboardShortcutHint('format-bold').attribute.value).toBe('Control+B')
    })

    it('does not follow the hint switch', async () => {
      const { attribute } = useKeyboardShortcutHint('open-note-box')
      const { isEnabled: areHintsEnabled } = useKeyboardShortcutHintsEnabled()

      areHintsEnabled.value = false
      await nextTick()

      expect(attribute.value).toBe('X')

      areHintsEnabled.value = true
      await nextTick()

      expect(attribute.value).toBe('X')
    })
  })

  describe('steps', () => {
    it('shows the steps only while the hints are on', async () => {
      const { steps } = useKeyboardShortcutHint('insert-user-mention')

      expect(steps.value).toBeUndefined()

      await enableKeyboardShortcutHints()

      expect(steps.value).toEqual([['@'], ['@']])
    })

    it('keeps keys side by side in one step', async () => {
      await enableKeyboardShortcutHints()

      expect(useKeyboardShortcutHint('list-move-up-down').steps.value).toEqual([
        ['arrowup', 'arrowdown'],
      ])
    })

    it('follows the key it is given', async () => {
      await enableKeyboardShortcutHints()

      const key = ref<KeyboardShortcutKey | undefined>('logout')
      const { attribute, steps } = useKeyboardShortcutHint(key)

      expect(attribute.value).toBe('Shift+L')
      expect(steps.value).toEqual([['shift', 'l']])

      key.value = undefined

      expect(attribute.value).toBeUndefined()
      expect(steps.value).toBeUndefined()
    })

    it('shows no steps for a shortcut that does not work', async () => {
      await enableKeyboardShortcutHints()
      await changeStoredFlag('false')

      const { attribute, steps } = useKeyboardShortcutHint('logout')

      expect(attribute.value).toBeUndefined()
      expect(steps.value).toBeUndefined()
    })
  })
})

describe('useKeyboardShortcutHints', () => {
  beforeEach(async () => {
    platform.isMac = false
    await enableKeyboardShortcutHints()
    mockPermissions(['ticket.agent'])
  })

  it('looks up the hint of any key', () => {
    const { attributeOf, stepsOf } = useKeyboardShortcutHints()

    expect(attributeOf('search')).toBe('S')
    expect(stepsOf('logout')).toEqual([['shift', 'l']])
    expect(attributeOf(undefined)).toBeUndefined()
    expect(stepsOf(undefined)).toBeUndefined()
  })
})
