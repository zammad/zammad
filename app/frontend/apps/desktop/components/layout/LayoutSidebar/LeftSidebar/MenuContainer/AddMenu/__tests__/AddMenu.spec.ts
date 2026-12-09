// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { renderComponent } from '#tests/support/components/index.ts'
import { initializeStore } from '#tests/support/components/initializeStore.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'

import AddMenu from '#desktop/components/layout/LayoutSidebar/LeftSidebar/MenuContainer/AddMenu/AddMenu.vue'
import { useSidebarDisplayStore } from '#desktop/components/layout/stores/sidebarDisplay.ts'
import { SidebarName } from '#desktop/components/layout/types.ts'

import type { AddMenuItem } from '../../../types.ts'

// Core adds only "New ticket", which makes the add menu a single action. A second item turns it into
//   a menu.
const { extraItems } = vi.hoisted(() => ({ extraItems: [] as AddMenuItem[] }))

vi.mock(
  '#desktop/components/layout/LayoutSidebar/LeftSidebar/MenuContainer/AddMenu/plugins/index.ts',
  async (importOriginal) => {
    const plugins = await importOriginal<{ default: AddMenuItem[] }>()

    return {
      get default() {
        return [...plugins.default, ...extraItems]
      },
    }
  },
)

describe('AddMenu', () => {
  beforeEach(() => {
    initializeStore()
    useSidebarDisplayStore().setCollapsed(SidebarName.Primary, true)
  })

  describe('create ticket action button', () => {
    it('renders action button', () => {
      mockPermissions(['ticket.agent', 'ticket.customer'])
      mockApplicationConfig({ customer_ticket_create: true })

      const wrapper = renderComponent(AddMenu, {
        router: true,
      })

      expect(wrapper.getByLabelText('New ticket')).toBeInTheDocument()
    })

    it('does not renders action button if user has not permission', () => {
      mockPermissions(['ticket.customer'])
      mockApplicationConfig({ customer_ticket_create: false })

      const wrapper = renderComponent(AddMenu, {
        router: true,
      })

      expect(wrapper.queryByLabelText('New ticket')).not.toBeInTheDocument()
    })
  })

  describe('keyboard shortcut of the create ticket action', () => {
    beforeEach(async () => {
      await enableKeyboardShortcutHints()
      mockPermissions(['ticket.agent'])
    })

    afterEach(() => {
      extraItems.length = 0
    })

    it('names it on the single action', () => {
      const view = renderComponent(AddMenu, { router: true })

      expect(view.getByLabelText('New ticket')).toHaveAttribute('aria-keyshortcuts', 'N')
    })

    it('names and shows it on the entry of the menu', async () => {
      extraItems.push({ key: 'example', label: 'Example', order: 200 })

      const view = renderComponent(AddMenu, { router: true })

      await view.events.click(view.getByIconName('plus-square-fill'))

      const entry = view.getByRole('link', { name: 'New ticket' })

      expect(entry).toHaveAttribute('aria-keyshortcuts', 'N')
      expect(entry.querySelector('kbd')).toHaveTextContent('N')
    })
  })
})
