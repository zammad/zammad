// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { within } from '@testing-library/vue'

import { getGraphQLMockCalls } from '#tests/graphql/builders/mocks.ts'
import renderComponent from '#tests/support/components/renderComponent.ts'
import { resetGlobalStates } from '#tests/support/mock-globalState.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { mockUserCurrent } from '#tests/support/mock-userCurrent.ts'
import {
  holdLockFromAnotherTab,
  mockWebLocks,
  unmockWebLocks,
} from '#tests/support/mock-webLocks.ts'
import { waitForNextTick, waitUntil, waitUntilSpyCalled } from '#tests/support/utils.ts'

import { changeStoredFlag } from '#shared/composables/useKeyboardShortcut/__tests__/support/changeStoredFlag.ts'
import { waitForOnlineNotificationDeleteMutationCalls } from '#shared/entities/online-notification/graphql/mutations/delete.mocks.ts'
import { OnlineNotificationDeleteAllDocument } from '#shared/entities/online-notification/graphql/mutations/deleteAll.api.ts'
import {
  mockOnlineNotificationDeleteAllMutationError,
  waitForOnlineNotificationDeleteAllMutationCalls,
} from '#shared/entities/online-notification/graphql/mutations/deleteAll.mocks.ts'
import {
  mockOnlineNotificationMarkAllAsSeenMutationError,
  waitForOnlineNotificationMarkAllAsSeenMutationCalls,
} from '#shared/entities/online-notification/graphql/mutations/markAllAsSeen.mocks.ts'
import { waitForOnlineNotificationSeenMutationCalls } from '#shared/entities/online-notification/graphql/mutations/seen.mocks.ts'
import { OnlineNotificationsDocument } from '#shared/entities/online-notification/graphql/queries/onlineNotifications.api.ts'
import { mockOnlineNotificationsQuery } from '#shared/entities/online-notification/graphql/queries/onlineNotifications.mocks.ts'
import { getOnlineNotificationsCountSubscriptionHandler } from '#shared/entities/online-notification/graphql/subscriptions/onlineNotificationsCount.mocks.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import { GraphQLErrorTypes } from '#shared/types/error.ts'
import emitter from '#shared/utils/emitter.ts'

import OnlineNotification from '#desktop/components/layout/LayoutSidebar/LeftSidebar/LeftSidebarHeader/OnlineNotification.vue'
import { BROWSER_NOTIFICATION_LOCK } from '#desktop/composables/useBrowserNotification.ts'

const playSoundSpy = vi.hoisted(() => vi.fn())

// Counts the calls and keeps the real composable, so the subscription mock stays in play.
const useOnlineNotificationCountSpy = vi.hoisted(() => vi.fn())

vi.mock(
  '#shared/entities/online-notification/composables/useOnlineNotificationCount.ts',
  async (importOriginal) => {
    const original =
      await importOriginal<
        typeof import('#shared/entities/online-notification/composables/useOnlineNotificationCount.ts')
      >()

    useOnlineNotificationCountSpy.mockImplementation(original.useOnlineNotificationCount)

    return { useOnlineNotificationCount: useOnlineNotificationCountSpy }
  },
)

const node = {
  id: convertToGraphQLId('OnlineNotification', 1),
  seen: false,
  createdAt: '2024-11-18T16:28:07Z',
  createdBy: {
    id: convertToGraphQLId('User', 1),
    fullname: 'Admin Foo',
    lastname: 'Foo',
    firstname: 'Admin',
    email: 'foo@admin.com',
    vip: false,
    outOfOffice: false,
    outOfOfficeStartAt: null,
    outOfOfficeEndAt: null,
    active: true,
    image: null,
  },
  typeName: 'update',
  objectName: 'Ticket',
  metaObject: {
    id: convertToGraphQLId('Ticket', 1),
    internalId: 1,
    title: 'Bunch of articles',
  },
}
const pageInfo = { endCursor: 'Nw', hasNextPage: false }

const mockNotificationList = (nodes: (typeof node)[]) =>
  mockOnlineNotificationsQuery({
    onlineNotifications: { edges: nodes.map((node) => ({ node })), pageInfo },
  })

const triggerUnseenCount = (unseenCount: number) =>
  getOnlineNotificationsCountSubscriptionHandler().trigger({
    onlineNotificationsCount: { unseenCount },
  })

// What the server does on a change: the list answers the refetch with the new
//   state, the count subscription announces it.
const changeNotificationList = async (
  listMock: ReturnType<typeof mockNotificationList>,
  nodes: (typeof node)[],
) => {
  listMock.updateDefaults({
    onlineNotifications: { edges: nodes.map((node) => ({ node })), pageInfo },
  })

  await triggerUnseenCount(nodes.filter((node) => !node.seen).length)
}

const waitForRefetch = async () => {
  await waitUntil(() => getGraphQLMockCalls(OnlineNotificationsDocument).length >= 2)
  await waitForNextTick(true)
}

vi.mock('#shared/composables/useOnlineNotification/useOnlineNotificationSound.ts', () => ({
  useOnlineNotificationSound: () => ({
    play: playSoundSpy,
    isEnabled: { value: true },
  }),
}))

const closeWebNotificationSpy = vi.fn()
const showWebNotificationSpy = vi.fn()
const requestPermissionSpy = vi.fn(() => Promise.resolve('granted'))

// The shared browser notification instance snapshots the permission when it is
//   created, so every example gets a fresh one.
vi.mock('@vueuse/core', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@vueuse/core')>()),
  createGlobalState: (await import('#tests/support/mock-globalState.ts')).createGlobalState,
}))

// The constructor is the spy for shown notifications. VueUse probes the support
//   with an untitled notification, which is not one.
const mockNotification = (permission: NotificationPermission) => {
  resetGlobalStates()

  Object.defineProperty(globalThis, 'Notification', {
    value: class {
      static permission = permission

      static requestPermission = requestPermissionSpy

      close = closeWebNotificationSpy

      constructor(title: string, options?: NotificationOptions) {
        if (title) showWebNotificationSpy(title, options)
      }
    },
    writable: true,
    configurable: true,
  })
}

const waitForConfirmationMock = vi.fn().mockImplementation(() => true)

vi.mock('#shared/composables/useConfirmation.ts', () => ({
  useConfirmation: () => ({
    waitForConfirmation: waitForConfirmationMock,
  }),
}))

describe('OnlineNotification', () => {
  afterEach(() => {
    unmockWebLocks()
  })

  beforeEach(() => {
    mockNotification('granted')

    // A tab in front takes the notification lock over, these examples start in the background.
    vi.spyOn(document, 'hasFocus').mockReturnValue(false)

    mockUserCurrent({
      preferences: {
        notification_sound: {
          enabled: true,
          notification_sound: 'Xylo.mp3',
        },
      },
    })
  })

  it('displays notification logo without unseen notifications', async () => {
    const wrapper = renderComponent(OnlineNotification, {
      props: { collapsed: false },
      slots: {
        default: '<CommonIcon name="logo" />',
      },
      router: true,
    })

    await triggerUnseenCount(0)

    expect(wrapper.getByRole('button', { name: 'Notifications' })).toBeInTheDocument()

    expect(wrapper.getByIconName('logo')).toBeInTheDocument()

    expect(
      wrapper.queryByRole('status', { name: 'Unseen notifications count' }),
    ).not.toBeInTheDocument()
  })

  it('displays unseen notifications count', async () => {
    const wrapper = renderComponent(OnlineNotification)

    await triggerUnseenCount(10)

    expect(wrapper.getByRole('status', { name: 'Unseen notifications count' })).toHaveTextContent(
      '10',
    )
  })

  it('reads the notification count through one composable call', () => {
    useOnlineNotificationCountSpy.mockClear()

    renderComponent(OnlineNotification)

    expect(useOnlineNotificationCountSpy).toHaveBeenCalledTimes(1)
  })

  it('makes a notification sound if a new unseen message comes in', async () => {
    const listMock = mockNotificationList([])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(playSoundSpy)

    expect(playSoundSpy).toHaveBeenCalled()
  })

  it('alerts for a new notification although the unseen count stays the same', async () => {
    const listMock = mockNotificationList([node])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(1)

    const newerNode = { ...node, id: convertToGraphQLId('OnlineNotification', 2) }

    // A full window: the oldest unseen entry drops out as the new one enters.
    listMock.updateDefaults({
      onlineNotifications: { edges: [{ node: newerNode }], pageInfo },
    })
    await triggerUnseenCount(1)

    await waitUntilSpyCalled(showWebNotificationSpy)

    expect(playSoundSpy).toHaveBeenCalledOnce()
    expect(showWebNotificationSpy).toHaveBeenCalledWith(
      expect.any(String),
      expect.objectContaining({ tag: newerNode.id }),
    )
  })

  it('alerts once when subscription updates overlap for the same notification', async () => {
    const listMock = mockNotificationList([])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    // One change creates several notifications, so the second update arrives
    //   while the refetch of the first one is still on the wire.
    const { refetch } = QueryHandler.prototype
    const refetchSpy = vi
      .spyOn(QueryHandler.prototype, 'refetch')
      .mockImplementation(async function (this: unknown) {
        await new Promise((resolve) => {
          setTimeout(resolve, 20)
        })
        return refetch.call(this as QueryHandler<Record<string, unknown>, Record<string, unknown>>)
      })

    // The Vitest config only clears call history, so the spy would outlive the test.
    onTestFinished(() => refetchSpy.mockRestore())

    listMock.updateDefaults({
      onlineNotifications: { edges: [{ node }], pageInfo },
    })
    await triggerUnseenCount(1)
    await triggerUnseenCount(1)

    await waitUntilSpyCalled(showWebNotificationSpy)
    await waitForNextTick(true)

    expect(playSoundSpy).toHaveBeenCalledOnce()
    expect(showWebNotificationSpy).toHaveBeenCalledOnce()
  })

  it('does not alert when an older unseen notification enters the list window', async () => {
    const seenNode = { ...node, id: convertToGraphQLId('OnlineNotification', 2), seen: true }
    const listMock = mockNotificationList([seenNode])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    // The seen entry was removed, so an unseen one from beyond the window takes its place.
    await changeNotificationList(listMock, [node])

    await waitForRefetch()

    expect(wrapper.getByRole('status', { name: 'Unseen notifications count' })).toHaveTextContent(
      '1',
    )
    expect(playSoundSpy).not.toHaveBeenCalled()
    expect(showWebNotificationSpy).not.toHaveBeenCalled()
  })

  it('does not alert for a notification that arrives seen', async () => {
    const listMock = mockNotificationList([])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [{ ...node, seen: true }])

    await waitForRefetch()

    expect(playSoundSpy).not.toHaveBeenCalled()
    expect(showWebNotificationSpy).not.toHaveBeenCalled()
  })

  it('does not play a notification sound if the sound is disabled', async () => {
    mockNotification('default')

    mockUserCurrent({
      preferences: {
        notification_sound: {
          enabled: false,
          notification_sound: 'Xylo.mp3',
        },
      },
    })

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(1)

    expect(playSoundSpy).not.toHaveBeenCalled()
  })

  it.each([true, false])(
    'does not ask for the notification permission on mount when the sound is %s',
    async (enabled) => {
      mockNotification('default')

      mockUserCurrent({
        preferences: {
          notification_sound: {
            enabled,
            notification_sound: 'Xylo.mp3',
          },
        },
      })

      renderComponent(OnlineNotification, {
        router: true,
      })

      await waitForNextTick()

      expect(requestPermissionSpy).not.toHaveBeenCalled()
    },
  )

  it('shows a browser notification when the permission is granted', async () => {
    const listMock = mockNotificationList([])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(showWebNotificationSpy)

    expect(showWebNotificationSpy).toHaveBeenCalledWith(
      expect.any(String),
      expect.objectContaining({ tag: node.id, silent: true }),
    )
    expect(requestPermissionSpy).not.toHaveBeenCalled()
  })

  it.each(['default', 'denied'] as const)(
    'skips the browser notification silently when the permission is %s',
    async (permission) => {
      mockNotification(permission)

      const listMock = mockNotificationList([])

      const wrapper = renderComponent(OnlineNotification, {
        router: true,
      })

      await triggerUnseenCount(0)

      await changeNotificationList(listMock, [node])

      await waitUntilSpyCalled(playSoundSpy)

      expect(showWebNotificationSpy).not.toHaveBeenCalled()
      expect(requestPermissionSpy).not.toHaveBeenCalled()
      expect(wrapper.getByRole('status', { name: 'Unseen notifications count' })).toHaveTextContent(
        '1',
      )
    },
  )

  it('leaves the browser notification to the tab the agent used last', async () => {
    mockWebLocks()
    holdLockFromAnotherTab(BROWSER_NOTIFICATION_LOCK)

    const listMock = mockNotificationList([])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(playSoundSpy)

    expect(showWebNotificationSpy).not.toHaveBeenCalled()
    expect(wrapper.getByRole('status', { name: 'Unseen notifications count' })).toHaveTextContent(
      '1',
    )
  })

  it('closes its browser notifications when another tab takes over', async () => {
    mockWebLocks()

    const listMock = mockNotificationList([])

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(showWebNotificationSpy)

    holdLockFromAnotherTab(BROWSER_NOTIFICATION_LOCK, true)

    await waitUntilSpyCalled(closeWebNotificationSpy)

    expect(closeWebNotificationSpy).toHaveBeenCalledOnce()
  })

  it('does not play a sound if the user has not granted permission', async () => {
    mockNotification('denied')

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(1)

    expect(playSoundSpy).not.toHaveBeenCalled()
  })

  it('does not play a sound if the user has a pending permission prompt', async () => {
    mockNotification('default')

    renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(1)

    expect(playSoundSpy).not.toHaveBeenCalled()
  })

  it('marks all notifications as read.', async () => {
    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node,
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'mark all as read' }))

    const calls = await waitForOnlineNotificationMarkAllAsSeenMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({})
  })

  it('marks all notifications for the same ticket as seen when one of them is clicked', async () => {
    const ticketNode = { ...node, metaObject: { __typename: 'Ticket', ...node.metaObject } }

    mockNotificationList([
      ticketNode,
      { ...ticketNode, id: convertToGraphQLId('OnlineNotification', 2) },
    ])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    expect(await wrapper.findByRole('button', { name: 'mark all as read' })).toBeInTheDocument()

    const links = await wrapper.findAllByRole('link', { name: /Bunch of articles/ })

    await wrapper.events.click(links[0])

    const calls = await waitForOnlineNotificationSeenMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({ objectId: ticketNode.metaObject.id })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    expect(await wrapper.findAllByRole('link', { name: /Bunch of articles/ })).toHaveLength(2)

    // The button is only offered while an unseen notification is left.
    expect(wrapper.queryByRole('button', { name: 'mark all as read' })).not.toBeInTheDocument()
  })

  it('marks a standalone notification as seen by its own ID', async () => {
    const standaloneNode = {
      ...node,
      typeName: 'bulk_job',
      objectName: 'OnlineNotificationStandalone',
      metaObject: {
        __typename: 'OnlineNotificationStandalone' as const,
        id: convertToGraphQLId('OnlineNotificationStandalone', 1),
        internalId: 1,
        data: {
          __typename: 'OnlineNotificationStandaloneBulkJobData' as const,
          total: 5,
          failedCount: 1,
        },
      },
    }

    mockOnlineNotificationsQuery({
      onlineNotifications: { edges: [{ node: standaloneNode }], pageInfo },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByText(/Bulk action completed/))

    const calls = await waitForOnlineNotificationSeenMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({ objectId: standaloneNode.id })
  })

  it('toggles the notifications with the a key, closing an active quick search first', async () => {
    mockPermissions(['ticket.agent'])
    mockNotificationList([node])

    const resetQuickSearch = vi.fn()
    emitter.on('reset-quick-search-field', resetQuickSearch)

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.keyboard('a')

    expect(resetQuickSearch).toHaveBeenCalledOnce()
    emitter.off('reset-quick-search-field', resetQuickSearch)

    expect(await wrapper.findByRole('button', { name: 'mark all as read' })).toBeInTheDocument()

    await wrapper.events.keyboard('a')

    await waitUntil(() => !wrapper.queryByRole('button', { name: 'mark all as read' }))
  })

  it('restores the unseen entries when marking all as read fails', async () => {
    mockOnlineNotificationMarkAllAsSeenMutationError('Something went wrong', {
      type: GraphQLErrorTypes.UnknownError,
    })

    mockNotificationList([node])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'mark all as read' }))

    await waitForOnlineNotificationMarkAllAsSeenMutationCalls()

    // The optimistic update marked the entry as seen and hid the button; the
    //   failed mutation has to bring both back.
    expect(await wrapper.findByRole('button', { name: 'mark all as read' })).toBeInTheDocument()
  })

  it('clears all notifications once everything is read', async () => {
    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node: { ...node, seen: true },
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'clear all' }))

    expect(waitForConfirmationMock).toHaveBeenCalled()

    const calls = await waitForOnlineNotificationDeleteAllMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({})
  })

  it("doesn't clear notifications when confirmation is cancelled", async () => {
    waitForConfirmationMock.mockImplementationOnce(() => false)

    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node: { ...node, seen: true },
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'clear all' }))

    expect(waitForConfirmationMock).toHaveBeenCalled()

    await waitForNextTick()

    expect(getGraphQLMockCalls(OnlineNotificationDeleteAllDocument)).toHaveLength(0)
  })

  it('keeps the focus away from the notification button while the confirmation is open', async () => {
    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node: { ...node, seen: true },
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    const notificationButton = wrapper.getByRole('button', { name: 'Notifications' })

    notificationButton.focus()
    await wrapper.events.keyboard('{Enter}')

    const clearAllButton = await wrapper.findByRole('button', { name: 'clear all' })

    // The popover moves the focus into its own tab trap after opening.
    await waitUntil(() => document.activeElement !== notificationButton)

    clearAllButton.focus()
    await wrapper.events.keyboard('{Enter}')

    expect(waitForConfirmationMock).toHaveBeenCalled()

    await waitForNextTick()
    await waitForNextTick()

    expect(notificationButton).not.toHaveFocus()
  })

  it('reopens the notification popover when the confirmation is cancelled', async () => {
    waitForConfirmationMock.mockImplementationOnce(() => false)

    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node: { ...node, seen: true },
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    const notificationButton = wrapper.getByRole('button', { name: 'Notifications' })

    notificationButton.focus()
    await wrapper.events.keyboard('{Enter}')

    const clearAllButton = await wrapper.findByRole('button', { name: 'clear all' })

    // The popover moves the focus into its own tab trap after opening.
    await waitUntil(() => document.activeElement !== notificationButton)

    clearAllButton.focus()
    await wrapper.events.keyboard('{Enter}')

    expect(waitForConfirmationMock).toHaveBeenCalled()

    expect(await wrapper.findByRole('button', { name: 'clear all' })).toBeInTheDocument()
    expect(notificationButton).not.toHaveFocus()
  })

  it('keeps working when clearing all notifications fails', async () => {
    mockOnlineNotificationDeleteAllMutationError('Something went wrong', {
      type: GraphQLErrorTypes.UnknownError,
    })

    const listMock = mockNotificationList([])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    // A new notification shows a web notification, which is the one that must survive
    //   the failed mutation.
    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(showWebNotificationSpy)

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'clear all' }))

    expect(waitForConfirmationMock).toHaveBeenCalled()

    await waitForOnlineNotificationDeleteAllMutationCalls()

    await waitForNextTick()
    await waitForNextTick()

    expect(closeWebNotificationSpy).not.toHaveBeenCalled()
  })

  it('closes open web notifications after clearing all notifications', async () => {
    const listMock = mockNotificationList([])

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await triggerUnseenCount(0)

    await changeNotificationList(listMock, [node])

    await waitUntilSpyCalled(showWebNotificationSpy)

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    await wrapper.events.click(await wrapper.findByRole('button', { name: 'clear all' }))

    await waitForOnlineNotificationDeleteAllMutationCalls()

    await waitUntilSpyCalled(closeWebNotificationSpy)

    expect(closeWebNotificationSpy).toHaveBeenCalled()
  })

  it('removes a notification', async () => {
    mockOnlineNotificationsQuery({
      onlineNotifications: {
        edges: [
          {
            node,
          },
        ],
        pageInfo: {
          endCursor: 'Nw',
          hasNextPage: false,
        },
      },
    })

    const wrapper = renderComponent(OnlineNotification, {
      router: true,
    })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Notifications' }))

    const list = await wrapper.findByRole('list')

    await wrapper.events.click(await within(list).findByRole('button'))

    const calls = await waitForOnlineNotificationDeleteMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({
      onlineNotificationId: node.id,
    })
  })

  it('names its shortcut on the button that carries the tooltip', async () => {
    mockPermissions(['ticket.agent'])
    await changeStoredFlag(null)

    const wrapper = renderComponent(OnlineNotification, { router: true })

    const button = wrapper.getByRole('button', { name: 'Notifications' })

    expect(button).toHaveAttribute('aria-keyshortcuts', 'A')
    expect(button).toHaveAttribute('data-tooltip', 'true')
  })
})
