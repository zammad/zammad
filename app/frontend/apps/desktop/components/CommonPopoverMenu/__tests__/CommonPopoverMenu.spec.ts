// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor, within } from '@testing-library/vue'
import { h } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'
import { i18n } from '#shared/i18n.ts'

import CommonPopover from '#desktop/components/CommonPopover/CommonPopover.vue'
import { usePopover } from '#desktop/components/CommonPopover/usePopover.ts'

import CommonPopoverMenu from '../CommonPopoverMenu.vue'

import type { MenuItem } from '../types.ts'

const html = String.raw
const fn = vi.fn()

describe('rendering section', () => {
  it('no output without default slot and items', () => {
    const view = renderComponent(CommonPopoverMenu, {
      props: {
        popover: null,
        headerLabel: 'Test Header',
      },
      router: true,
    })

    expect(view.queryByText('Test Header')).not.toBeInTheDocument()
  })

  it('if have header prop, renders header', () => {
    const view = renderComponent(CommonPopoverMenu, {
      props: {
        popover: null,
        headerLabel: 'Test Header',
        items: [
          {
            label: 'Example',
          },
        ],
      },
      router: true,
      store: true,
    })

    expect(view.getByText('Test Header')).toBeInTheDocument()
  })

  it('if have header slot, renders header', () => {
    const view = renderComponent(CommonPopoverMenu, {
      props: {
        popover: null,
      },
      slots: {
        header: '<div>Test Header</div>',
        default: 'Example',
      },
      router: true,
    })

    expect(view.getByText('Test Header')).toBeInTheDocument()
  })

  it('rendering items', () => {
    const items: MenuItem[] = [
      { key: 'login', link: '/login', label: 'Login' },
      { key: 'dashboard', link: '/', label: 'Link' },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    expect(view.getByText('Login')).toBeInTheDocument()
    expect(view.getByText('Link')).toBeInTheDocument()
  })

  it('rendering only items with permission', () => {
    const items: MenuItem[] = [
      { key: 'login', link: '/login', label: 'Login' },
      { key: 'dashboard', link: '/', label: 'Link', permission: ['example'] },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    expect(view.getByText('Login')).toBeInTheDocument()
    expect(view.queryByText('Link')).not.toBeInTheDocument()
  })

  it('support click handler on item', async () => {
    const clickHandler = vi.fn()

    const items: MenuItem[] = [{ key: 'example', onClick: clickHandler, label: 'Example' }]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    await view.events.click(view.getByText('Example'))

    expect(clickHandler).toHaveBeenCalledOnce()
  })

  it('renders an item as unavailable and does not invoke its click handler', async () => {
    const clickHandler = vi.fn()

    const items: MenuItem[] = [
      {
        key: 'example',
        label: 'Example',
        onClick: clickHandler,
        disabled: () => true,
        disabledText: 'Not available right now.',
      },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    const item = view.getByRole('button', { name: 'Example' })

    expect(item).toHaveAttribute('aria-disabled', 'true')
    expect(item).toHaveAttribute('aria-description', 'Not available right now.')

    await view.events.click(item)

    expect(clickHandler).not.toHaveBeenCalled()
  })

  it('explains an unavailable item also over its truncated label', async () => {
    const items: MenuItem[] = [
      {
        key: 'example',
        label: 'Example',
        disabled: () => true,
        disabledText: 'Not available right now.',
      },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    const label = view.getByText('Example', { selector: 'span' })
    Object.defineProperty(label, 'offsetWidth', { configurable: true, value: 50 })
    Object.defineProperty(label, 'scrollWidth', { configurable: true, value: 200 })

    await view.events.hover(label)

    await waitFor(() =>
      expect(view.getByRole('tooltip', { hidden: true })).toHaveTextContent(
        'Not available right now.',
      ),
    )
  })

  it('renders a grouped item as unavailable and does not invoke its click handler', async () => {
    const clickHandler = vi.fn()

    const items: MenuItem[] = [
      {
        key: 'example',
        label: 'Example',
        groupLabel: 'Example group',
        onClick: clickHandler,
        disabled: () => true,
        disabledText: 'Not available right now.',
      },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    const item = view.getByRole('menuitem', { name: 'Example' })

    expect(item).toHaveAttribute('aria-disabled', 'true')
    expect(item).toHaveAttribute('aria-description', 'Not available right now.')

    await view.events.click(item)

    expect(clickHandler).not.toHaveBeenCalled()
  })

  it('close popover on click on item or avoid closing', async () => {
    const clickHandlerExample = vi.fn()
    const clickHandlerOther = vi.fn()

    const view = renderComponent({
      components: { CommonPopover, CommonPopoverMenu },
      template: html`
        <CommonPopover ref="popover" :owner="popoverTarget"
          ><CommonPopoverMenu :popover="popover" :items="items"
        /></CommonPopover>
        <button ref="popoverTarget" @click="toggle">Click me</button>
      `,
      setup() {
        const { popover, popoverTarget, toggle } = usePopover()

        const items: MenuItem[] = [
          { key: 'example', onClick: clickHandlerExample, label: 'Example' },
          {
            key: 'other',
            onClick: clickHandlerOther,
            label: 'Other',
            noCloseOnClick: true,
          },
        ]

        return {
          items,
          toggle,
          popover,
          popoverTarget,
        }
      },
    })

    await view.events.click(view.getByText('Click me'))

    expect(view.queryByText('Example')).toBeInTheDocument()

    await view.events.click(view.getByText('Example'))
    expect(clickHandlerExample).toHaveBeenCalledOnce()

    expect(view.queryByText('Example')).not.toBeInTheDocument()

    await view.events.click(view.getByText('Click me'))

    await view.events.click(view.getByText('Other'))
    expect(clickHandlerOther).toHaveBeenCalledOnce()

    expect(view.queryByText('Other')).toBeInTheDocument()
  })

  it('can use an own component for item rendering', async () => {
    const CustomComponent = (props: any) => {
      return h('div', `Example ${props.label}`)
    }
    CustomComponent.props = ['label']

    const items: MenuItem[] = [{ key: 'menu-item', component: CustomComponent, label: 'Menu item' }]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    expect(view.getByText('Example Menu item')).toBeInTheDocument()
  })

  it('yields entity data on show if prop is passed', async () => {
    renderComponent(CommonPopoverMenu, {
      props: {
        popover: null,
        headerLabel: 'Test Header',
        entity: {
          id: 'example',
          name: 'vitest',
        },
        items: [
          {
            label: 'Example',
            show: (event: { id: string; name: string }) => {
              fn(event)
              return true
            },
          },
        ],
      },
      router: true,
      store: true,
    })

    expect(fn).toBeCalledWith({ id: 'example', name: 'vitest' })
  })

  it('supports display of groups', () => {
    const items = [
      { key: 'group-test', label: 'group test', groupLabel: 'test group' },
      {
        key: 'group-test-2',
        label: 'group test 2',
        groupLabel: 'test group',
      },
      {
        key: 'group-test-2',
        label: 'group test 3',
        groupLabel: 'test group',
      },
      {
        key: 'single-group-test-2',
        label: 'single-group test 3',
        groupLabel: 'single group',
      },
      { key: 'single-test', label: 'single test' },
    ]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    const testGroup = view.getByRole('group', { name: 'test group' })

    expect(
      within(testGroup)
        .getAllByRole('menuitem')
        .map((item) => item.textContent),
    ).toEqual(['group test', 'group test 2', 'group test 3'])
    expect(
      within(testGroup).getByRole('heading', { name: 'test group', level: 3 }),
    ).toBeInTheDocument()

    const singleGroup = view.getByRole('group', { name: 'single group' })

    expect(
      within(singleGroup)
        .getAllByRole('menuitem')
        .map((item) => item.textContent),
    ).toEqual(['single-group test 3'])
    expect(
      within(singleGroup).getByRole('heading', { name: 'single group', level: 3 }),
    ).toBeInTheDocument()

    expect(view.getByRole('button', { name: 'single test' })).toBeInTheDocument()
  })

  it('translates the group label', () => {
    i18n.setTranslationMap(new Map([['test group', 'Testgruppe']]))
    onTestFinished(() => i18n.setTranslationMap(new Map()))

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items: [{ key: 'group-test', label: 'group test', groupLabel: 'test group' }],
      },
      router: true,
    })

    expect(view.getByRole('group', { name: 'Testgruppe' })).toBeInTheDocument()
  })

  it('shows message if no items are available', () => {
    const items: MenuItem[] = [{ key: 'shared-draft', label: 'Shared draft', show: () => false }]

    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items,
      },
      router: true,
    })

    expect(view.baseElement).toHaveTextContent('No items available')
  })
})

describe('keyboard shortcut of an item', () => {
  beforeEach(enableKeyboardShortcutHints)

  it.each([
    ['a list', 'button', [{ key: 'logout', label: 'Sign out', keyboardShortcut: 'logout' }]],
    [
      'a group',
      'menuitem',
      [{ key: 'logout', label: 'Sign out', keyboardShortcut: 'logout', groupLabel: 'Session' }],
    ],
  ])('names and shows the keys of an item in %s', (_, role, items) => {
    const view = renderComponent(CommonPopoverMenu, {
      shallow: false,
      props: {
        popover: null,
        items: items as MenuItem[],
      },
      router: true,
    })

    const control = view.getByRole(role, { name: 'Sign out' })

    expect(control).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
    expect(control.querySelectorAll('kbd')).toHaveLength(2)
  })
})
