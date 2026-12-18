// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getByRole, waitFor } from '@testing-library/vue'
import { toRef } from 'vue'
import { type RouteRecordRaw } from 'vue-router'

import { getByIconName } from '#tests/support/components/iconQueries.ts'
import { renderComponent } from '#tests/support/components/index.ts'
import { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import {
  EnumTaskbarEntity,
  EnumTaskbarEntityAccess,
  EnumTicketStateColorCode,
} from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { waitForUserCurrentTaskbarItemDeleteMutationCalls } from '#desktop/entities/user/current/graphql/mutations/userCurrentTaskbarItemDelete.mocks.ts'
import {
  mockUserCurrentTaskbarItemListPrioMutation,
  waitForUserCurrentTaskbarItemListPrioMutationCalls,
} from '#desktop/entities/user/current/graphql/mutations/userCurrentTaskbarItemListPrio.mocks.ts'
import {
  mockUserCurrentTaskbarItemListQuery,
  waitForUserCurrentTaskbarItemListQueryCalls,
} from '#desktop/entities/user/current/graphql/queries/userCurrentTaskbarItemList.mocks.ts'
import { getUserCurrentTaskbarItemListUpdatesSubscriptionHandler } from '#desktop/entities/user/current/graphql/subscriptions/userCurrentTaskbarItemListUpdates.mocks.ts'
import { getUserCurrentTaskbarItemUpdatesSubscriptionHandler } from '#desktop/entities/user/current/graphql/subscriptions/userCurrentTaskbarItemUpdates.mocks.ts'
import { useUserCurrentTaskbarTabsStore } from '#desktop/entities/user/current/stores/taskbarTabs.ts'

import UserTaskbarTabs, { type Props } from '../UserTaskbarTabs.vue'

import '#tests/graphql/builders/mocks.ts'

const waitForVariantConfirmationMock = vi
  .fn()
  .mockImplementation((variant) => variant === 'unsaved')

vi.mock('#shared/composables/useConfirmation.ts', async () => ({
  useConfirmation: () => ({
    waitForVariantConfirmation: waitForVariantConfirmationMock,
  }),
}))

const renderUserTaskbarTabs = async (
  options: {
    props?: Partial<Props>
    routerRoutes?: RouteRecordRaw[]
  } = {},
) => {
  const wrapper = renderComponent(UserTaskbarTabs, {
    router: true,
    store: true,
    dialog: true,
    ...options,
  })

  await waitForUserCurrentTaskbarItemListQueryCalls()
  await waitForNextTick() // initial list render
  await waitForNextTick() // computed async for teleport content

  return wrapper
}

describe('UserTaskbarTabs.vue', () => {
  beforeAll(() => {
    mockApplicationConfig({
      ticket_hook: 'Ticket#',
      ui_task_mananger_max_task_count: 30,
    })
  })

  it.each([{ collapsed: false }, { collapsed: true }])(
    'does not render anything in case taskbar is empty (collapsed: $collapsed)',
    async ({ collapsed }) => {
      mockUserCurrentTaskbarItemListQuery({
        userCurrentTaskbarItemList: [],
      })

      const wrapper = await renderUserTaskbarTabs({
        props: {
          collapsed,
        },
      })

      expect(wrapper.queryByText('Tabs')).not.toBeInTheDocument()

      expect(
        wrapper.queryByRole('button', {
          name: 'List of all user taskbar tabs',
        }),
      ).not.toBeInTheDocument()
    },
  )

  it('renders ticket tab', async () => {
    // Rely on the default ticket tab from the `UserTaskbarItem` factory.
    const wrapper = await renderUserTaskbarTabs({
      routerRoutes: [
        {
          path: '/',
          name: 'Main',
          component: { template: '<div></div>' },
        },
        {
          path: '/tickets/1',
          name: 'Test',
          component: { template: '<div></div>' },
        },
      ],
    })

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    const tab = wrapper.getByRole('treeitem')

    expect(getByIconName(tab, 'check-circle-no')).toBeInTheDocument()
    expect(tab).toHaveTextContent('Welcome to Zammad!')

    const link = getByRole(tab, 'link')

    expect(link).toHaveAttribute('href', '/desktop/tickets/1')
    expect(link).toHaveAccessibleName('Ticket#53001 - Welcome to Zammad!')
    expect(link).not.toHaveClass('router-link-active router-link-exact-active')

    // Test active background based on the open state.
    const router = getTestRouter()
    await router.push('/tickets/1')

    expect(link).toHaveClass('router-link-active router-link-exact-active')

    expect(getByRole(tab, 'button', { name: 'Close this tab' })).toBeInTheDocument()
  })

  it('renders ticket create tab', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 1),
          key: 'TicketCreateScreen-999',
          callback: EnumTaskbarEntity.TicketCreate,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'UserTaskbarItemEntityTicketCreate',
            uid: '999',
            title: 'Test title',
            createArticleTypeKey: 'phone-in',
          },
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    const tab = wrapper.getByRole('treeitem')

    expect(getByIconName(tab, 'pencil')).toBeInTheDocument()
    expect(tab).toHaveTextContent('Received call: Test title')

    const link = getByRole(tab, 'link')

    expect(link).toHaveAttribute('href', '/desktop/tickets/create/999')
    expect(link).toHaveAccessibleName('Received call: Test title')

    expect(getByRole(tab, 'button', { name: 'Close this tab' })).toBeInTheDocument()
  })

  it('renders forbidden tab', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 999),
          key: 'Ticket-999',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Forbidden,
          entity: null,
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    const tab = wrapper.getByRole('treeitem')

    const icon = getByIconName(tab, 'no-ticket-access')

    // eslint-disable-next-line no-restricted-syntax -- the active tab differs from the inactive one only in the icon colour
    expect(icon).not.toHaveClass('text-white!')
    expect(tab).toHaveTextContent('Access denied')

    const link = getByRole(tab, 'link')

    expect(link).toHaveAttribute('href', '/desktop/tickets/999')

    expect(link).toHaveAccessibleName('You have insufficient rights to view this object.')

    expect(getByRole(tab, 'button', { name: 'Close this tab' })).toBeInTheDocument()

    toRef(useUserCurrentTaskbarTabsStore(), 'activeTaskbarTabEntityKey').value = 'Ticket-999'

    // eslint-disable-next-line no-restricted-syntax -- the active tab differs from the inactive one only in the icon colour
    await waitFor(() => expect(icon).toHaveClass('text-white!'))
  })

  it('renders not found tab', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 999),
          key: 'Ticket-999',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.NotFound,
          entity: null,
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    const tab = wrapper.getByRole('treeitem')

    const icon = getByIconName(tab, 'emoji-dizzy')

    // eslint-disable-next-line no-restricted-syntax -- the active tab differs from the inactive one only in the icon colour
    expect(icon).not.toHaveClass('text-white!')
    expect(tab).toHaveTextContent('Not found')

    const link = getByRole(tab, 'link')

    expect(link).toHaveAttribute('href', '/desktop/tickets/999')
    expect(link).toHaveAccessibleName('This object could not be found.')

    expect(getByRole(tab, 'button', { name: 'Close this tab' })).toBeInTheDocument()

    toRef(useUserCurrentTaskbarTabsStore(), 'activeTaskbarTabEntityKey').value = 'Ticket-999'

    // eslint-disable-next-line no-restricted-syntax -- the active tab differs from the inactive one only in the icon colour
    await waitFor(() => expect(icon).toHaveClass('text-white!'))
  })

  it('renders popover button in collapsed mode', async () => {
    // Rely on the default ticket tab from the `UserTaskbarItem` factory.
    const wrapper = await renderUserTaskbarTabs({
      props: {
        collapsed: true,
      },
    })

    expect(wrapper.queryByText('Tabs')).not.toBeInTheDocument()

    const popoverButton = wrapper.getByRole('button', {
      name: 'List of all user taskbar tabs',
    })

    expect(getByIconName(popoverButton, 'card-list')).toBeInTheDocument()

    await wrapper.events.click(popoverButton)

    const popover = wrapper.getByRole('region', {
      name: 'List of all user taskbar tabs',
    })

    const tab = getByRole(popover, 'treeitem')

    expect(getByIconName(tab, 'check-circle-no')).toBeInTheDocument()
    expect(tab).toHaveTextContent('Welcome to Zammad!')

    const link = getByRole(tab, 'link')

    expect(link).toHaveAttribute('href', '/desktop/tickets/1')
    expect(link).toHaveAccessibleName('Ticket#53001 - Welcome to Zammad!')

    await wrapper.events.click(link)

    expect(link).toHaveClass('router-link-active router-link-exact-active')

    expect(getByRole(tab, 'button', { name: 'Close this tab' })).toBeInTheDocument()
  })

  it('implements tab updates subscription', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [],
    })

    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.queryByText('Tabs')).not.toBeInTheDocument()

    // Add item.
    await getUserCurrentTaskbarItemUpdatesSubscriptionHandler().trigger({
      userCurrentTaskbarItemUpdates: {
        addItem: {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 42),
          key: 'Ticket-42',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 42),
            internalId: 42,
            number: '53042',
            title: 'Test ticket title',
            stateColorCode: EnumTicketStateColorCode.Pending,
            state: {
              __typename: 'TicketState',
              name: 'pending reminder',
            },
          },
        },
        updateItem: null,
        removeItem: null,
      },
    })

    expect(wrapper.queryByText('Tabs')).toBeInTheDocument()
    expect(wrapper.getByText('Test ticket title')).toBeInTheDocument()

    // Update item.
    await getUserCurrentTaskbarItemUpdatesSubscriptionHandler().trigger({
      userCurrentTaskbarItemUpdates: {
        addItem: null,
        updateItem: {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 42),
          key: 'Ticket-42',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 42),
            internalId: 42,
            number: '53042',
            title: 'New ticket title',
            stateColorCode: EnumTicketStateColorCode.Open,
            state: {
              __typename: 'TicketState',
              name: 'open',
            },
          },
        },
        removeItem: null,
      },
    })

    expect(wrapper.queryByText('Test ticket title')).not.toBeInTheDocument()
    expect(wrapper.getByText('New ticket title')).toBeInTheDocument()

    // Remove item.
    await getUserCurrentTaskbarItemUpdatesSubscriptionHandler().trigger({
      userCurrentTaskbarItemUpdates: {
        addItem: null,
        updateItem: null,
        removeItem: convertToGraphQLId('Taskbar', 42),
      },
    })

    expect(wrapper.queryByText('New ticket title')).not.toBeInTheDocument()
  })

  it('supports updating the tabs after they got reordered', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 1),
          key: 'TicketCreateScreen-999',
          callback: EnumTaskbarEntity.TicketCreate,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'UserTaskbarItemEntityTicketCreate',
            uid: '999',
            title: 'First ticket',
            createArticleTypeKey: 'phone-in',
          },
          prio: 1,
          formId: 'foo',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 2),
          key: 'Ticket-42',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 42),
            internalId: 42,
            number: '53042',
            title: 'Second ticket',
            stateColorCode: EnumTicketStateColorCode.Pending,
            state: {
              __typename: 'TicketState',
              name: 'pending reminder',
            },
          },
          prio: 2,
          formId: 'bar',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    let tabs = wrapper.getAllByRole('treeitem')

    expect(tabs).toHaveLength(2)
    expect(tabs[0]).toHaveTextContent('First ticket')
    expect(tabs[1]).toHaveTextContent('Second ticket')

    // Neither tab has anything to lose, so closing needs no question and the buttons stay red.
    expect(getByRole(tabs[0], 'button', { name: 'Close this tab' })).toHaveClass('bg-red-400')
    expect(getByRole(tabs[1], 'button', { name: 'Close this tab' })).toHaveClass('bg-red-400')

    // Reorder tabs.
    await getUserCurrentTaskbarItemListUpdatesSubscriptionHandler().trigger({
      userCurrentTaskbarItemListUpdates: {
        __typename: 'UserCurrentTaskbarItemListUpdatesPayload',
        taskbarItemList: [
          {
            __typename: 'UserTaskbarItem',
            id: convertToGraphQLId('Taskbar', 2),
            prio: 1,
          },
          {
            __typename: 'UserTaskbarItem',
            id: convertToGraphQLId('Taskbar', 1),
            prio: 2,
          },
        ],
      },
    })

    tabs = wrapper.getAllByRole('treeitem')

    expect(tabs).toHaveLength(2)
    expect(tabs[0]).toHaveTextContent('Second ticket')
    expect(tabs[1]).toHaveTextContent('First ticket')
  })

  it('supports reordering tabs via keyboard drag-and-drop', async () => {
    mockUserCurrentTaskbarItemListPrioMutation({
      userCurrentTaskbarItemListPrio: {
        __typename: 'UserCurrentTaskbarItemListPrioPayload',
        success: true,
        errors: [],
      },
    })

    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 1),
          key: 'Ticket-41',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 41),
            internalId: 41,
            number: '53041',
            title: 'First ticket',
            stateColorCode: EnumTicketStateColorCode.Open,
            state: {
              __typename: 'TicketState',
              name: 'open',
            },
          },
          prio: 1,
          formId: 'foo',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 2),
          key: 'Ticket-42',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 42),
            internalId: 42,
            number: '53042',
            title: 'Second ticket',
            stateColorCode: EnumTicketStateColorCode.Pending,
            state: {
              __typename: 'TicketState',
              name: 'pending reminder',
            },
          },
          prio: 2,
          formId: 'bar',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    let tabs = wrapper.getAllByRole('treeitem')
    expect(tabs).toHaveLength(2)
    expect(tabs[0]).toHaveTextContent('First ticket')
    expect(tabs[1]).toHaveTextContent('Second ticket')

    // Focus on the sortable list and select the first item
    const list = wrapper.getByRole('tree', { name: 'User taskbar tabs' })
    list.focus()

    const messageNodeId = 'announcer-message'

    expect(list.getAttribute('aria-describedby')).toBe(messageNodeId)

    // The announcer writes its message a moment after the region was touched, so that
    //   a repeated or freshly inserted message still reaches the screen reader.
    const expectAnnouncement = (message: string) =>
      waitFor(() => expect(wrapper.getByTestId(messageNodeId)).toHaveTextContent(message))

    await expectAnnouncement(
      'Sortable list focused. Use up and down arrows to navigate items. Press Space to select an item and again on another item to swap them.',
    )

    await wrapper.events.keyboard('{Space}') // select first

    await expectAnnouncement(
      'Ticket-41 selected. Use arrow keys to choose drop position, then press Space.',
    )

    // Move to second item and confirm swap
    await wrapper.events.keyboard('{ArrowDown}')

    await expectAnnouncement('Focus on Ticket-42')

    await wrapper.events.keyboard('{Space}') // swap first <-> second

    await expectAnnouncement('Swapped Ticket-41 with Ticket-42. Ticket-41 moved to position 2.')

    const calls = await waitForUserCurrentTaskbarItemListPrioMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({
      list: [
        { id: convertToGraphQLId('Taskbar', 2), prio: 1 },
        { id: convertToGraphQLId('Taskbar', 1), prio: 2 },
      ],
    })

    tabs = wrapper.getAllByRole('treeitem')

    await waitFor(() => expect(tabs[0]).toHaveTextContent('Second ticket'))

    expect(tabs[1]).toHaveTextContent('First ticket')
  })

  it('supports closing tabs', async () => {
    // Rely on the default ticket tab from the `UserTaskbarItem` factory.
    const wrapper = await renderUserTaskbarTabs()

    expect(wrapper.getByText('Tabs')).toBeInTheDocument()

    const tab = wrapper.getByRole('treeitem')

    const closeButton = getByRole(tab, 'button', { name: 'Close this tab' })

    // A dirty tab asks before it closes, so its button is not red.
    expect(closeButton).toHaveClass('bg-green-200')
    expect(closeButton).not.toHaveClass('bg-red-400')

    await wrapper.events.click(closeButton)

    const calls = await waitForUserCurrentTaskbarItemDeleteMutationCalls()

    expect(waitForVariantConfirmationMock).toHaveBeenCalled()

    expect(calls.at(-1)?.variables).toEqual({
      id: convertToGraphQLId('Taskbar', 1),
    })

    expect(tab).not.toBeInTheDocument()
  })

  it('supports redirecting to previous route when the current tab is closed', async () => {
    mockUserCurrentTaskbarItemListQuery({
      userCurrentTaskbarItemList: [
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 1),
          key: 'TicketCreateScreen-999',
          callback: EnumTaskbarEntity.TicketCreate,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'UserTaskbarItemEntityTicketCreate',
            uid: '999',
            title: 'First ticket',
            createArticleTypeKey: 'phone-in',
          },
          prio: 1,
          formId: 'foo',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
        {
          __typename: 'UserTaskbarItem',
          id: convertToGraphQLId('Taskbar', 2),
          key: 'Ticket-42',
          callback: EnumTaskbarEntity.TicketZoom,
          entityAccess: EnumTaskbarEntityAccess.Granted,
          entity: {
            __typename: 'Ticket',
            id: convertToGraphQLId('Ticket', 42),
            internalId: 42,
            number: '53042',
            title: 'Second ticket',
            stateColorCode: EnumTicketStateColorCode.Pending,
            state: {
              __typename: 'TicketState',
              name: 'pending reminder',
            },
          },
          prio: 2,
          formId: 'bar',
          changed: false,
          dirty: false,
          notify: false,
          updatedAt: '2024-07-24T15:42:28.212Z',
        },
      ],
    })

    const wrapper = await renderUserTaskbarTabs()

    // Simulate currently active tab by changing the store state directly.
    //   Normally, this would be set by the route navigation guard (`activeTaskbarTab`).
    const activeTaskbarTabEntityKey = toRef(
      useUserCurrentTaskbarTabsStore(),
      'activeTaskbarTabEntityKey',
    )

    activeTaskbarTabEntityKey.value = 'TicketCreateScreen-999'

    // Simulate the history stack by visiting different routes before the current one.
    const router = getTestRouter()
    await router.push('/tickets/42')
    await router.push('/tickets/create/999')

    const tabs = wrapper.getAllByRole('treeitem')

    expect(tabs).toHaveLength(2)

    await wrapper.events.click(getByRole(tabs[0], 'button', { name: 'Close this tab' }))

    await waitForUserCurrentTaskbarItemDeleteMutationCalls()

    expect(tabs[0]).not.toBeInTheDocument()

    await getUserCurrentTaskbarItemUpdatesSubscriptionHandler().trigger({
      userCurrentTaskbarItemUpdates: {
        addItem: null,
        updateItem: null,
        removeItem: convertToGraphQLId('Taskbar', 1),
      },
    })

    expect(wrapper, 'correctly redirects to the previous route').toHaveCurrentUrl('/tickets/42')
  })
  describe('keyboard shortcuts', () => {
    const ticketCreateTab = {
      __typename: 'UserTaskbarItem' as const,
      id: convertToGraphQLId('Taskbar', 1),
      key: 'TicketCreateScreen-999',
      callback: EnumTaskbarEntity.TicketCreate,
      entityAccess: EnumTaskbarEntityAccess.Granted,
      entity: {
        __typename: 'UserTaskbarItemEntityTicketCreate' as const,
        uid: '999',
        title: 'First ticket',
        createArticleTypeKey: 'phone-in',
      },
      prio: 1,
      formId: 'foo',
      changed: false,
      dirty: false,
      notify: false,
      updatedAt: '2024-07-24T15:42:28.212Z',
    }

    const ticketTab = (internalId: number, prio: number, dirty = false) => ({
      __typename: 'UserTaskbarItem' as const,
      id: convertToGraphQLId('Taskbar', internalId),
      key: `Ticket-${internalId}`,
      callback: EnumTaskbarEntity.TicketZoom,
      entityAccess: EnumTaskbarEntityAccess.Granted,
      entity: {
        __typename: 'Ticket' as const,
        id: convertToGraphQLId('Ticket', internalId),
        internalId,
        number: `530${internalId}`,
        title: `Ticket ${internalId}`,
        stateColorCode: EnumTicketStateColorCode.Open,
        state: { __typename: 'TicketState' as const, name: 'open' },
      },
      prio,
      formId: `form-${internalId}`,
      changed: false,
      dirty,
      notify: false,
      updatedAt: '2024-07-24T15:42:28.212Z',
    })

    const renderTabs = async (activeTabEntityKey?: string) => {
      mockUserCurrentTaskbarItemListQuery({
        userCurrentTaskbarItemList: [ticketCreateTab, ticketTab(42, 2), ticketTab(43, 3, true)],
      })

      const wrapper = await renderUserTaskbarTabs()

      toRef(useUserCurrentTaskbarTabsStore(), 'activeTaskbarTabEntityKey').value =
        activeTabEntityKey

      return wrapper
    }

    it('activates the next tab with shift+right, wrapping around after the last one', async () => {
      const wrapper = await renderTabs('Ticket-42')

      await wrapper.events.keyboard('{Shift>}{ArrowRight}{/Shift}')
      await waitFor(() => expect(wrapper).toHaveCurrentUrl('/tickets/43'))

      toRef(useUserCurrentTaskbarTabsStore(), 'activeTaskbarTabEntityKey').value = 'Ticket-43'

      await wrapper.events.keyboard('{Shift>}{ArrowRight}{/Shift}')
      await waitFor(() => expect(wrapper).toHaveCurrentUrl('/tickets/create/999'))
    })

    it('activates the previous tab with shift+left, wrapping around before the first one', async () => {
      const wrapper = await renderTabs('TicketCreateScreen-999')

      await wrapper.events.keyboard('{Shift>}{ArrowLeft}{/Shift}')

      await waitFor(() => expect(wrapper).toHaveCurrentUrl('/tickets/43'))
    })

    it.each<[string, `/${string}`]>([
      ['{ArrowRight}', '/tickets/create/999'],
      ['{ArrowLeft}', '/tickets/43'],
    ])(
      'starts at the outermost tab without an active one (shift+%s)',
      async (arrow, expectedUrl) => {
        const wrapper = await renderTabs()

        await wrapper.events.keyboard(`{Shift>}${arrow}{/Shift}`)

        await waitFor(() => expect(wrapper).toHaveCurrentUrl(expectedUrl))
      },
    )

    it('does not switch tabs while text is selected', async () => {
      const wrapper = await renderTabs('Ticket-42')
      const router = getTestRouter()
      const currentPath = router.currentRoute.value.fullPath

      const range = document.createRange()
      range.selectNodeContents(wrapper.getByText('Ticket 42'))
      window.getSelection()?.addRange(range)

      await wrapper.events.keyboard('{Shift>}{ArrowRight}{/Shift}')

      expect(router.currentRoute.value.fullPath).toBe(currentPath)

      window.getSelection()?.removeAllRanges()
    })

    it('closes the active tab with shift+w', async () => {
      const wrapper = await renderTabs('Ticket-42')

      await wrapper.events.keyboard('{Shift>}W{/Shift}')

      const calls = await waitForUserCurrentTaskbarItemDeleteMutationCalls()

      expect(calls.at(-1)?.variables).toEqual({ id: convertToGraphQLId('Taskbar', 42) })
      expect(wrapper.queryByText('Ticket 42')).not.toBeInTheDocument()
    })

    it('asks before closing an active tab with unsaved changes', async () => {
      waitForVariantConfirmationMock.mockClear()

      const wrapper = await renderTabs('Ticket-43')

      await wrapper.events.keyboard('{Shift>}W{/Shift}')

      await waitForUserCurrentTaskbarItemDeleteMutationCalls()

      expect(waitForVariantConfirmationMock).toHaveBeenCalledWith(
        'unsaved',
        undefined,
        'ticket-unsaved-Ticket-43',
      )
    })

    it('does nothing without an active tab', async () => {
      const wrapper = await renderTabs()

      await wrapper.events.keyboard('{Shift>}W{/Shift}')

      expect(wrapper.getAllByRole('treeitem')).toHaveLength(3)
    })
  })
})
