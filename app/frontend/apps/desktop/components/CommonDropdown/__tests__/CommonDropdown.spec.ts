// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { renderComponent } from '#tests/support/components/index.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'

import CommonDropdown from '#desktop/components/CommonDropdown/CommonDropdown.vue'
import type { DropdownItem } from '#desktop/components/CommonDropdown/types.ts'

vi.mock('#shared/utils/browser.ts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('#shared/utils/browser.ts')>()),
  isMac: () => false,
}))

const dropdownItems = [
  {
    label: 'Option 1',
    key: 'option1',
  },
  {
    label: 'Option 2',
    key: 'option2',
  },
]

describe('CommonDropdown', () => {
  it('supports displaying of dropdown with action items', async () => {
    const wrapper = renderComponent(CommonDropdown, {
      props: {
        items: dropdownItems,
        actionLabel: 'text-dropdown',
      },
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'text-dropdown' }))

    expect(await wrapper.findByRole('menu')).toBeInTheDocument()
    expect(wrapper.queryByRole('checkbox')).not.toBeInTheDocument()
  })

  it('emits event when dropdown item is clicked', async () => {
    const wrapper = renderComponent(CommonDropdown, {
      props: {
        items: dropdownItems,
        actionLabel: 'action-dropdown',
      },
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'action-dropdown' }))

    expect(await wrapper.findByRole('menu')).toBeInTheDocument()

    await wrapper.events.click(wrapper.getByRole('button', { name: dropdownItems[0].label }))

    expect(wrapper.emitted('handle-action')).toEqual([[dropdownItems[0]]])
  })

  it('supports displaying of dropdown with select items', async () => {
    const selectedItem = dropdownItems[0]

    const wrapper = renderComponent(CommonDropdown, {
      props: {
        dropdownItems,
        items: dropdownItems,
      },
      router: true,
      vModel: {
        modelValue: selectedItem,
      },
    })

    expect(wrapper.getByRole('button', { name: selectedItem.label })).toBeInTheDocument()

    await wrapper.events.click(wrapper.getByText(dropdownItems[0].label))

    const checkboxes = await wrapper.findAllByRole('checkbox')

    expect(checkboxes).toHaveLength(2)

    await wrapper.events.click(wrapper.getByText(dropdownItems[1].label))

    expect(await wrapper.findByRole('button', { name: dropdownItems[1].label })).toBeInTheDocument()
  })

  it('shows the keyboard shortcut of a select item', async () => {
    await enableKeyboardShortcutHints()
    mockPermissions(['ticket.agent'])

    const items: DropdownItem[] = [
      ...dropdownItems,
      { label: 'Sign out', key: 'logout', keyboardShortcut: 'logout' },
    ]

    const wrapper = renderComponent(CommonDropdown, {
      props: { items },
      router: true,
      vModel: {
        modelValue: items[0],
      },
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: items[0].label }))

    const item = await wrapper.findByRole('checkbox', { name: /Sign out/ })

    expect(item).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
    expect([...item.querySelectorAll('kbd')].map((key) => key.textContent)).toEqual(['Shift', 'L'])
  })

  it('supports setting custom trigger', async () => {
    const wrapper = renderComponent(CommonDropdown, {
      props: {
        items: dropdownItems,
        actionLabel: 'custom-trigger-dropdown',
      },
      slots: {
        trigger: '<button>Custom Trigger</button>',
      },
      router: true,
    })

    expect(wrapper.getByRole('button', { name: 'Custom Trigger' })).toBeInTheDocument()
  })
})
