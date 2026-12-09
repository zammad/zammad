// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { partition } from 'lodash-es'

import { isModifier } from '#shared/composables/useKeyboardEventBus/keyboardCombination.ts'
import { isMac } from '#shared/utils/browser.ts'
import { capitalize } from '#shared/utils/formatter.ts'

import type { KeyboardShortcutPlatform } from './types.ts'

// A key drawn as an icon names itself to screen readers through `label`.
interface KeyboardShortcutKeyDisplay {
  label: string
  icon?: string
}

// `name` is the spelling of `KeyboardEvent.key`, which `aria-keyshortcuts` uses.
const ARROW_KEYS: Record<string, { name: string; label: string }> = {
  arrowup: { name: 'ArrowUp', label: '▲' },
  arrowdown: { name: 'ArrowDown', label: '▼' },
  arrowleft: { name: 'ArrowLeft', label: '◀' },
  arrowright: { name: 'ArrowRight', label: '▶' },
}

// Key names are not translated, like the ones of the old desktop view.
const PLATFORM_KEYS: Record<
  KeyboardShortcutPlatform,
  Record<string, KeyboardShortcutKeyDisplay>
> = {
  mac: {
    meta: { icon: 'keyboard-shortcut-key-meta', label: 'Command' },
    control: { icon: 'keyboard-shortcut-key-control', label: 'Control' },
    alt: { icon: 'keyboard-shortcut-key-alt', label: 'Option' },
    shift: { icon: 'keyboard-shortcut-key-shift', label: 'Shift' },
  },
  other: {
    control: { label: 'Ctrl' },
  },
}

export const getKeyboardShortcutPlatform = (): KeyboardShortcutPlatform =>
  isMac() ? 'mac' : 'other'

export const getKeyboardShortcutKeyDisplay = (
  key: string,
  platform: KeyboardShortcutPlatform,
): KeyboardShortcutKeyDisplay => {
  const arrow = ARROW_KEYS[key]
  if (arrow) return { icon: `keyboard-shortcut-key-${key}`, label: arrow.label }

  return PLATFORM_KEYS[platform][key] ?? { label: capitalize(key) }
}

const toAttributeKey = (key: string) => ARROW_KEYS[key]?.name ?? capitalize(key)

// A step with several keys besides its modifiers shows alternatives side by side, which the
//   attribute lists one after another.
const toAttributeShortcuts = (step: string[]) => {
  const [modifiers, keys] = partition(step, isModifier)

  return keys.map((key) => [...modifiers, key].map(toAttributeKey).join('+'))
}

/**
 * The value of `aria-keyshortcuts` for the steps of a catalogue row. The attribute has no "then",
 *   so a sequence is written as one shortcut per step.
 */
export const toKeyboardShortcutAttribute = (steps: string[][]) =>
  steps.flatMap(toAttributeShortcuts).join(' ')

/**
 * The steps of an `aria-keyshortcuts` value, in the key identifiers of the catalogue.
 */
export const parseKeyboardShortcutAttribute = (value: string) =>
  value
    .split(' ')
    .filter(Boolean)
    .map((shortcut) => shortcut.split('+').map((key) => key.toLowerCase()))
