// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed, toValue, type MaybeRefOrGetter } from 'vue'

import { getKeyboardShortcut } from './keyboardShortcutCatalogue.ts'
import { getKeyboardShortcutPlatform, toKeyboardShortcutAttribute } from './keyboardShortcutKeys.ts'
import { useKeyboardShortcutHintsEnabled } from './useKeyboardShortcutHintsEnabled.ts'
import { useKeyboardShortcutUsable } from './useKeyboardShortcutUsable.ts'

import type { KeyboardShortcutKey } from './types.ts'

/**
 * Looks up the hint of any shortcut of the catalogue, e.g. for the entries of a list. Reactive
 *   where it is called, such as in a template.
 *
 * `attribute` is the value of `aria-keyshortcuts`, as long as the shortcut works for the current
 *   user. It names the shortcut to screen readers, so the hint switch does not touch it. `steps`
 *   are the keys a control draws itself, only while the hint switch is on.
 */
export const useKeyboardShortcutHints = () => {
  const isUsable = useKeyboardShortcutUsable()
  const { isEnabled: areHintsEnabled } = useKeyboardShortcutHintsEnabled()

  const usableSteps = (key: KeyboardShortcutKey | undefined) => {
    if (!key) return undefined

    const entry = getKeyboardShortcut(key)
    if (!isUsable(entry)) return undefined

    return entry.displayKeys[getKeyboardShortcutPlatform()]
  }

  const attributeOf = (key: KeyboardShortcutKey | undefined) => {
    const steps = usableSteps(key)

    return steps && toKeyboardShortcutAttribute(steps)
  }

  const stepsOf = (key: KeyboardShortcutKey | undefined) =>
    areHintsEnabled.value ? usableSteps(key) : undefined

  return { attributeOf, stepsOf }
}

/**
 * The hint of a single shortcut of the catalogue, see `useKeyboardShortcutHints`.
 */
export const useKeyboardShortcutHint = (key: MaybeRefOrGetter<KeyboardShortcutKey | undefined>) => {
  const { attributeOf, stepsOf } = useKeyboardShortcutHints()

  return {
    attribute: computed(() => attributeOf(toValue(key))),
    steps: computed(() => stepsOf(toValue(key))),
  }
}
