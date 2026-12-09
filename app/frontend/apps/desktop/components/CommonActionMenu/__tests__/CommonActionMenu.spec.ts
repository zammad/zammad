// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import renderComponent from '#tests/support/components/renderComponent.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'
import type { ObjectLike } from '#shared/types/utils.ts'

import CommonActionMenu from '#desktop/components/CommonActionMenu/CommonActionMenu.vue'
import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'

import type { Props } from '../CommonActionMenu.vue'

const fn = vi.fn()

describe('CommonActionMenu', () => {
  const actions: MenuItem[] = [
    {
      key: 'delete-foo',
      label: 'Delete Foo',
      icon: 'trash3',
      show: () => true,
      onClick: (entity?: ObjectLike) => {
        fn(entity?.id)
      },
    },
    {
      key: 'change-foo',
      label: 'Change Foo',
      icon: 'user-settings',
      show: () => true,
      onClick: (entity?: ObjectLike) => {
        fn(entity?.id)
      },
    },
  ]

  const renderActionMenu = async (actions: MenuItem[], props?: Partial<Props>) => {
    return renderComponent(CommonActionMenu, {
      router: true,
      props: {
        ...props,
        entity: {
          id: 'foo-test-action',
        },
        actions,
      },
    })
  }

  describe('Multiple Actions', () => {
    it('shows action menu button by default', async () => {
      const view = await renderActionMenu(actions)
      expect(view.getByIconName('three-dots-vertical')).toBeInTheDocument()
    })

    it('show not content when no item exists', async () => {
      const view = await renderActionMenu([
        {
          ...actions[0],
          show: () => false,
        },
        {
          ...actions[1],
          show: () => false,
        },
        {
          key: 'example',
          label: 'Example',
          show: () => false,
        },
      ])

      expect(view.queryByIconName('three-dots-vertical')).not.toBeInTheDocument()
    })

    it('calls onClick handler when action is clicked', async () => {
      const view = await renderActionMenu(actions)

      await view.events.click(view.getByIconName('three-dots-vertical'))

      expect(view.getByIconName('trash3')).toBeInTheDocument()
      expect(view.getByIconName('user-settings')).toBeInTheDocument()

      await view.events.click(view.getByText('Change Foo'))

      expect(fn).toHaveBeenCalledWith('foo-test-action')
    })

    it('finds corresponding a11y controls', async () => {
      const view = await renderActionMenu(actions)

      await view.events.click(view.getByIconName('three-dots-vertical'))
      const id = view.getByLabelText('Action menu button').getAttribute('aria-controls')

      const popover = document.getElementById(id as string)

      expect(popover?.getAttribute('id')).toEqual(id)
    })

    it('sets a custom aria label on single action button', async () => {
      const view = await renderActionMenu(actions, {
        customMenuButtonLabel: 'Custom Action Menu Label',
      })

      await view.rerender({
        customMenuButtonLabel: 'Custom Action Menu Label',
      })

      expect(view.getByLabelText('Custom Action Menu Label')).toBeInTheDocument()
    })
  })

  describe('keyboard shortcut of an action', () => {
    beforeEach(enableKeyboardShortcutHints)

    it('names and shows the keys of an action in the menu', async () => {
      const view = await renderActionMenu([
        ...actions,
        { key: 'logout', label: 'Sign out', keyboardShortcut: 'logout', show: () => true },
      ])

      await view.events.click(view.getByIconName('three-dots-vertical'))

      const control = view.getByRole('button', { name: 'Sign out' })

      expect(control).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
      expect(control.querySelectorAll('kbd')).toHaveLength(2)
    })

    it.each([
      ['button', 'button', {}],
      ['link', 'link', { link: '/logout' }],
    ] as const)('names it on a single action %s', async (_, role, item) => {
      const view = await renderActionMenu([
        {
          key: 'logout',
          label: 'Sign out',
          icon: 'box-arrow-in-right',
          keyboardShortcut: 'logout',
          show: () => true,
          ...item,
        },
      ])

      expect(view.getByRole(role, { name: 'Sign out' })).toHaveAttribute(
        'aria-keyshortcuts',
        'Shift+L',
      )
    })
  })

  describe('single action mode', () => {
    it('adds aria label on single action button', async () => {
      const view = await renderActionMenu([actions[0]])

      expect(view.getByLabelText('Delete Foo')).toBeInTheDocument()
    })

    it('supports single action mode', async () => {
      const view = await renderActionMenu([actions[0]])

      expect(view.queryByIconName('three-dots-vertical')).not.toBeInTheDocument()

      expect(view.getByIconName('trash3')).toBeInTheDocument()
    })

    it('calls onClick handler when action is clicked', async () => {
      const view = await renderActionMenu([actions[0]])

      await view.events.click(view.getByIconName('trash3'))

      expect(fn).toHaveBeenCalledWith('foo-test-action')
    })

    it('renders single action if prop is set', async () => {
      const view = await renderActionMenu([actions[0]], {
        noSingleActionMode: true,
      })

      expect(view.queryByIconName('trash3')).not.toBeInTheDocument()

      await view.events.click(view.getByIconName('three-dots-vertical'))

      expect(view.getByIconName('trash3')).toBeInTheDocument()
    })

    it('sets a custom aria label on single action', async () => {
      const view = await renderActionMenu([
        {
          key: 'delete-foo',
          label: 'Delete Foo',
          ariaLabel: 'Custom Delete Foo',
          icon: 'trash3',
          onClick: (entity?: ObjectLike) => {
            fn(entity?.id)
          },
        },
      ])

      expect(view.getByLabelText('Custom Delete Foo')).toBeInTheDocument()

      await view.rerender({
        actions: [
          {
            key: 'delete-foo',
            label: 'Delete Foo',
            ariaLabel: (entity: ObjectLike) => `label ${entity.id}`,
            icon: 'trash3',
            onClick: (entity?: ObjectLike) => {
              fn(entity?.id)
            },
          },
        ],
      })
      expect(view.getByLabelText('label foo-test-action')).toBeInTheDocument()
    })

    it('supports disabling action menu', async () => {
      const actions = [
        {
          key: 'delete-foo',
          label: 'Delete Foo',
          icon: 'trash3',
          show: () => true,
          onClick: (entity?: ObjectLike) => {
            fn(entity?.id)
          },
        },
        {
          key: 'change-foo',
          label: 'Change Foo',
          icon: 'user-settings',
          show: () => true,
          onClick: (entity?: ObjectLike) => {
            fn(entity?.id)
          },
        },
      ]

      // Testing if single action is presented
      const wrapper = await renderActionMenu(actions, {
        disabled: true,
      })

      expect(wrapper.getByRole('button', { name: 'Action menu button' })).toBeDisabled()

      await wrapper.rerender({
        actions: [actions[0]],
        disabled: true,
      })

      expect(wrapper.getByRole('button', { name: 'Delete Foo' })).toBeDisabled()
    })
  })
})
