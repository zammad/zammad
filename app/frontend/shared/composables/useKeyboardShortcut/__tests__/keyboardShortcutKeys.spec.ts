// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { partition } from 'lodash-es'

import { keyboardShortcutCatalogue } from '../keyboardShortcutCatalogue.ts'
import {
  getKeyboardShortcutKeyDisplay,
  getKeyboardShortcutPlatform,
  parseKeyboardShortcutAttribute,
  toKeyboardShortcutAttribute,
} from '../keyboardShortcutKeys.ts'

const { platform } = vi.hoisted(() => ({ platform: { isMac: false } }))

vi.mock('#shared/utils/browser.ts', () => ({ isMac: () => platform.isMac }))

const entries = keyboardShortcutCatalogue.flatMap((group) =>
  group.subGroups.flatMap((subGroup) => subGroup.entries),
)

describe('getKeyboardShortcutPlatform', () => {
  it.each([
    ['macOS', true, 'mac'],
    ['Windows and Linux', false, 'other'],
  ])('resolves %s', (_, isMac, expected) => {
    platform.isMac = isMac

    expect(getKeyboardShortcutPlatform()).toBe(expected)
  })
})

describe('getKeyboardShortcutKeyDisplay', () => {
  it.each([
    ['meta', { icon: 'keyboard-shortcut-key-meta', label: 'Command' }],
    ['control', { icon: 'keyboard-shortcut-key-control', label: 'Control' }],
    ['alt', { icon: 'keyboard-shortcut-key-alt', label: 'Option' }],
    ['shift', { icon: 'keyboard-shortcut-key-shift', label: 'Shift' }],
  ])('draws %s as a symbol with its name on macOS', (key, display) => {
    expect(getKeyboardShortcutKeyDisplay(key, 'mac')).toEqual(display)
  })

  it.each([
    ['control', 'Ctrl'],
    ['shift', 'Shift'],
  ])('names %s elsewhere', (key, label) => {
    expect(getKeyboardShortcutKeyDisplay(key, 'other')).toEqual({ label })
  })

  it.each(['mac', 'other'] as const)(
    'shows letters in uppercase and Enter by name on %s',
    (platform) => {
      expect(getKeyboardShortcutKeyDisplay('b', platform)).toEqual({ label: 'B' })
      expect(getKeyboardShortcutKeyDisplay('enter', platform)).toEqual({ label: 'Enter' })
      expect(getKeyboardShortcutKeyDisplay('?', platform)).toEqual({ label: '?' })
      expect(getKeyboardShortcutKeyDisplay('1', platform)).toEqual({ label: '1' })
    },
  )

  it.each(['mac', 'other'] as const)('draws the arrow keys as icons on %s', (platform) => {
    expect(getKeyboardShortcutKeyDisplay('arrowup', platform)).toEqual({
      icon: 'keyboard-shortcut-key-arrowup',
      label: '▲',
    })
  })

  it.each(['mac', 'other'] as const)('shows every key of the catalogue on %s', (platform) => {
    entries
      .flatMap((entry) => entry.displayKeys[platform].flat())
      .forEach((key) => {
        const display = getKeyboardShortcutKeyDisplay(key, platform)

        expect(display.label).toBeTruthy()
        expect(display.label).not.toMatch(/^[a-z]/)
      })
  })
})

describe('toKeyboardShortcutAttribute', () => {
  it.each([
    [[['meta', 'b']], 'Meta+B'],
    [[['control', 'shift', 'v']], 'Control+Shift+V'],
    [[['control', 'alt', 'f']], 'Control+Alt+F'],
    [[['shift', 'arrowright']], 'Shift+ArrowRight'],
    [[['meta', 'enter']], 'Meta+Enter'],
    [[['?']], '?'],
  ])('writes %j as %s', (steps, value) => {
    expect(toKeyboardShortcutAttribute(steps)).toBe(value)
  })

  it('writes a typed sequence as one shortcut per step', () => {
    expect(toKeyboardShortcutAttribute([['@'], ['@']])).toBe('@ @')
  })

  it('writes keys shown side by side as alternatives', () => {
    expect(toKeyboardShortcutAttribute([['arrowup', 'arrowdown']])).toBe('ArrowUp ArrowDown')
  })
})

describe('parseKeyboardShortcutAttribute', () => {
  it('reads every shortcut as a step of key identifiers', () => {
    expect(parseKeyboardShortcutAttribute('Control+Shift+V ArrowUp')).toEqual([
      ['control', 'shift', 'v'],
      ['arrowup'],
    ])
  })

  it('ignores surplus spaces', () => {
    expect(parseKeyboardShortcutAttribute(' .   . ')).toEqual([['.'], ['.']])
  })
})

// The cheat sheet draws `displayKeys`, the tooltip the keys read back out of the attribute.
//   Keys side by side stand for alternatives, which are never hinted.
describe.each(['mac', 'other'] as const)('round trip of the catalogue on %s', (platform) => {
  const [hintable, sideBySide] = partition(
    entries,
    (entry) =>
      toKeyboardShortcutAttribute(entry.displayKeys[platform]).split(' ').length ===
      entry.displayKeys[platform].length,
  )

  it('leaves out only the rows with keys side by side', () => {
    expect(sideBySide.map((entry) => entry.key)).toEqual([
      'list-move-up-down',
      'list-move-left-right',
      'navigate-articles',
    ])
  })

  it.each(hintable.map((entry) => [entry.key, entry.displayKeys[platform]] as const))(
    'reads back the keys of %s',
    (_, displayKeys) => {
      expect(parseKeyboardShortcutAttribute(toKeyboardShortcutAttribute(displayKeys))).toEqual(
        displayKeys,
      )
    },
  )
})
