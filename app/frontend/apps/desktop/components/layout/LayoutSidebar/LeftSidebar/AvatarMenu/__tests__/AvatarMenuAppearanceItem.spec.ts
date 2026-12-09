// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import '#tests/graphql/builders/mocks.ts'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { mockUserCurrent } from '#tests/support/mock-userCurrent.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'
import { EnumAppearanceTheme } from '#shared/graphql/types.ts'
import { useSessionStore } from '#shared/stores/session.ts'

import AvatarMenuAppearanceItem from '../AvatarMenuAppearanceItem.vue'

describe('avatar menu appearance item', () => {
  it('renders menu item with switcher', async () => {
    mockUserCurrent({
      lastname: 'Doe',
      firstname: 'John',
      preferences: {
        theme: EnumAppearanceTheme.Dark,
      },
    })

    const view = renderComponent(AvatarMenuAppearanceItem, {
      props: {
        label: 'Appearance',
      },
    })

    expect(view.getByText('Appearance')).toBeInTheDocument()
    const appearanceSwitch = view.getByRole('checkbox', { name: 'Dark mode' })

    expect(appearanceSwitch).toBeChecked()

    await view.events.click(appearanceSwitch)

    expect(appearanceSwitch).not.toBeChecked()

    const session = useSessionStore()

    expect(session.user?.preferences?.theme).toBe(EnumAppearanceTheme.Light)
  })

  it('names its shortcut on the item and shows the keys after the switch', async () => {
    await enableKeyboardShortcutHints()
    mockPermissions(['user_preferences.appearance'])

    const view = renderComponent(AvatarMenuAppearanceItem, {
      props: {
        label: 'Appearance',
        keyboardShortcut: 'toggle-dark-mode',
      },
    })

    const control = view.getByRole('button', { name: 'Appearance' })

    expect(control).toHaveAttribute('aria-keyshortcuts', 'D')
    expect(control.querySelector('kbd')).toBeNull()

    const key = view.getByText('D', { selector: 'kbd' })
    const appearanceSwitch = view.getByRole('checkbox', { name: 'Dark mode' })

    expect(appearanceSwitch.compareDocumentPosition(key)).toBe(Node.DOCUMENT_POSITION_FOLLOWING)
  })
})
