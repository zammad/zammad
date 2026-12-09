// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor } from '@testing-library/vue'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { changeStoredFlag } from '#shared/composables/useKeyboardShortcut/__tests__/support/changeStoredFlag.ts'
import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'
import { KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY } from '#shared/composables/useKeyboardShortcut/useKeyboardShortcutHintsEnabled.ts'

import CommonPopoverMenuItem from '../CommonPopoverMenuItem.vue'

vi.mock('#shared/utils/browser.ts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('#shared/utils/browser.ts')>()),
  isMac: () => false,
}))

const keysOf = (element: HTMLElement) =>
  Array.from(element.querySelectorAll('kbd')).map((key) => key.textContent)

const truncate = (element: HTMLElement) => {
  Object.defineProperty(element, 'offsetWidth', { configurable: true, value: 50 })
  Object.defineProperty(element, 'scrollWidth', { configurable: true, value: 200 })
}

const renderMenuItem = (props: any = {}, slots: any = {}) => {
  return renderComponent(CommonPopoverMenuItem, {
    props,
    slots,
    shallow: false,
    router: true,
    store: true,
  })
}

describe('rendering item for section', () => {
  it('renders a link, if link is provided', () => {
    const view = renderMenuItem({
      link: '/',
      label: 'Test Title',
    })

    expect(view.getByTestId('popover-menu-item').tagName).toBe('A')
    expect(view.getByText('Test Title')).toBeInTheDocument()
  })

  it('has an icon, if provided', () => {
    const view = renderMenuItem({
      link: '/',
      icon: 'search',
    })

    expect(view.getByIconName('search')).toBeInTheDocument()
  })

  it('has an external link icon, if link is external', () => {
    const view = renderMenuItem({
      link: '/',
      linkExternal: true,
    })

    expect(view.getByIconName('box-arrow-up-right')).toBeInTheDocument()
  })
})

describe('keyboard shortcut of an item', () => {
  beforeEach(async () => {
    await enableKeyboardShortcutHints()
    mockPermissions(['ticket.agent'])
  })

  it.each([
    ['button', { label: 'Sign out' }, 'BUTTON'],
    ['link', { label: 'Sign out', link: '/logout' }, 'A'],
  ])('shows the keys of a %s item and names them on its control', (_, props, tagName) => {
    const view = renderMenuItem({ ...props, keyboardShortcut: 'logout' })

    const control = view.getByTestId('popover-menu-item')

    expect(control.tagName).toBe(tagName)
    expect(control).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
    expect(keysOf(control)).toEqual(['Shift', 'L'])
    expect(control.querySelectorAll('[aria-hidden="true"] kbd')).toHaveLength(2)
    expect(view.getByRole(tagName === 'A' ? 'link' : 'button')).toHaveAccessibleName('Sign out')
  })

  it('keeps the attribute but hides the keys while the hints are off', async () => {
    await changeStoredFlag(null, KEYBOARD_SHORTCUT_HINTS_STORAGE_KEY)

    const view = renderMenuItem({ label: 'Sign out', keyboardShortcut: 'logout' })

    const control = view.getByTestId('popover-menu-item')

    expect(control).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
    expect(keysOf(control)).toEqual([])
  })

  it('keeps the attribute but leaves the keys to its caller when told so', () => {
    const view = renderMenuItem({
      label: 'Sign out',
      keyboardShortcut: 'logout',
      hideKeyboardShortcutKeys: true,
    })

    const control = view.getByTestId('popover-menu-item')

    expect(control).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
    expect(keysOf(control)).toEqual([])
  })

  it('drops both for a shortcut of the switch while shortcuts are off', async () => {
    await changeStoredFlag('false')

    const view = renderMenuItem({ label: 'Sign out', keyboardShortcut: 'logout' })

    const control = view.getByTestId('popover-menu-item')

    expect(control).not.toHaveAttribute('aria-keyshortcuts')
    expect(keysOf(control)).toEqual([])
  })

  it('shows nothing for a shortcut the user cannot use', () => {
    mockPermissions([])

    const view = renderMenuItem({ label: 'Notifications', keyboardShortcut: 'notifications' })

    const control = view.getByTestId('popover-menu-item')

    expect(control).not.toHaveAttribute('aria-keyshortcuts')
    expect(keysOf(control)).toEqual([])
  })

  it('shows the steps of a sequence with "then"', () => {
    const view = renderMenuItem({ label: 'Mention', keyboardShortcut: 'insert-user-mention' })

    const control = view.getByTestId('popover-menu-item')

    expect(keysOf(control)).toEqual(['@', '@'])
    expect(control).toHaveTextContent(/then/)
  })

  it('looks as before without a shortcut', () => {
    const view = renderMenuItem({ label: 'Profile settings' })

    const control = view.getByTestId('popover-menu-item')

    expect(control).not.toHaveAttribute('aria-keyshortcuts')
    expect(keysOf(control)).toEqual([])
  })
})

describe('label that does not fit', () => {
  it('shows the full label in a tooltip', async () => {
    const view = renderMenuItem({ label: 'Format as strikethrough' })

    const label = view.getByText('Format as strikethrough', { selector: 'span' })
    truncate(label)

    await view.events.hover(label)

    await waitFor(() =>
      expect(view.getByRole('tooltip', { hidden: true })).toHaveTextContent(
        'Format as strikethrough',
      ),
    )
    expect(view.getByRole('button')).toHaveAccessibleName('Format as strikethrough')
  })

  it('leaves the tooltip to a disabled item', async () => {
    vi.useFakeTimers()
    onTestFinished(() => {
      vi.useRealTimers()
    })

    const view = renderMenuItem({ label: 'Format as strikethrough', 'aria-disabled': true })

    const label = view.getByText('Format as strikethrough', { selector: 'span' })
    truncate(label)

    await view.events.hover(label)
    vi.advanceTimersByTime(350)

    expect(view.queryByRole('tooltip', { hidden: true })).not.toBeInTheDocument()
  })
})
