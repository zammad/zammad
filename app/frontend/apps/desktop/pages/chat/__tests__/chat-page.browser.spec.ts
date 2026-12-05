// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { beforeEach, describe, expect, it, onTestFinished } from 'vitest'
import { page, userEvent } from 'vitest/browser'
import { config } from 'vitest-browser-vue'
import { defineComponent, h } from 'vue'

import { mountComponent } from '#tests/browser/utils.ts'

import { EnumChatSessionState } from '#shared/graphql/types.ts'

import {
  chatSession,
  colleague,
  currentAgent,
  mockAgentState,
  mockChatSessions,
  runningSession,
  salesTopic,
  waitingSessions,
  supportTopic,
} from '#desktop/entities/chat/__tests__/mocks/chat-data.ts'
import { useChatWindowsStore } from '#desktop/entities/chat/stores/chatWindows.ts'

import Chat from '../views/Chat.vue'

// Vue Test Utils puts an element of its own in place of a transition, which has no height to pass on.
config.global.stubs = { transition: false, 'transition-group': false }

// Inside the main area, which hides what overflows it, not pushed below it by the windows' area.
const expectInView = (element: Element) => {
  const main = document.querySelector('main')!.getBoundingClientRect()
  const { top, bottom } = element.getBoundingClientRect()

  expect(top).toBeGreaterThan(main.top)
  expect(bottom).toBeLessThan(main.bottom)
}

// The page fills the screen, as the layout of the app gives it its height.
const Screen = defineComponent({
  setup: () => () => h('div', { class: 'flex h-screen flex-col' }, [h(Chat)]),
})

const visitPage = () =>
  mountComponent(
    Screen,
    {},
    { config: { chat: true }, permissions: ['chat.agent'], userId: currentAgent.id },
  )

// What a click at the middle of the element would hit, not something laid over it.
const expectClickable = (element: Element) => {
  const { left, top, width, height } = element.getBoundingClientRect()

  expect(element.contains(document.elementFromPoint(left + width / 2, top + height / 2))).toBe(true)
}

describe('Chat page in the browser', () => {
  beforeEach(() => page.viewport(1280, 800))

  it('lets the agent without a subscribed topic open the settings from the page', async () => {
    // Among several topics the agent has to choose; a single one the server takes on its own.
    mockAgentState({ topics: [salesTopic, supportTopic] })

    await visitPage()

    const button = page.getByRole('button', { name: 'Settings' })

    await expect.element(button).toBeVisible()
    expectClickable(button.element())
  })

  it('shows the empty page in the middle of the page', async () => {
    mockAgentState()

    await visitPage()

    const heading = page.getByRole('heading', { name: 'No waiting customers' })

    await expect.element(heading).toBeVisible()
    expectInView(heading.element())
  })

  it('shows the empty page in the middle of the page once the last window is closed', async () => {
    // A conversation that has ended, which is what lets the agent close its window.
    const ended = chatSession(1, { state: EnumChatSessionState.Closed, user: currentAgent })

    mockAgentState()
    mockChatSessions([ended])

    await visitPage()

    useChatWindowsStore().openWindow(ended.id)

    await page.getByRole('button', { name: 'Close window' }).click()

    const heading = page.getByRole('heading', { name: 'No waiting customers' })

    await expect.element(heading).toBeVisible()
    await expect.poll(() => page.getByRole('region').elements()).toHaveLength(0)
    expectInView(heading.element())
  })

  it('shows the waiting customers in the middle of the page', async () => {
    mockAgentState({ waitingQueues: [{ topic: supportTopic, sessions: waitingSessions(2) }] })

    await visitPage()

    const button = page.getByRole('button', { name: 'Accept chat' })

    await expect.element(button).toBeVisible()
    expectInView(button.element())
    expectClickable(button.element())
  })

  describe('toolbar', () => {
    const settings = () => page.getByRole('button', { name: 'Settings' })

    const breadcrumb = () => page.getByRole('heading', { name: 'Chat' })

    // The first and the last control of the toolbar.
    const acceptTab = () => page.getByRole('button', { name: /^Waiting customers/ })

    const agentsTrigger = () => page.getByRole('button', { name: 'Show active agents' })

    const label = () => page.getByText('Active agents', { exact: true })

    const visitPageAt = async (width: number) => {
      await page.viewport(width, 800)

      mockAgentState()

      await visitPage()

      await expect.element(settings()).toBeVisible()
      await expect.element(agentsTrigger()).toBeVisible()
    }

    const top = (element: Element) => element.getBoundingClientRect().top

    const bottom = (element: Element) => element.getBoundingClientRect().bottom

    const expectHeaderClickable = () => {
      expectClickable(settings().element())
      expectClickable(breadcrumb().element())
    }

    const expectRowOfItsOwn = () => {
      expect(top(acceptTab().element())).toBeGreaterThanOrEqual(bottom(settings().element()))
      expect(top(agentsTrigger().element())).toBeGreaterThanOrEqual(bottom(settings().element()))
      expectInView(acceptTab().element())
    }

    it('shares the row of the breadcrumb on a wide page', async () => {
      await visitPageAt(1280)

      expect(top(acceptTab().element())).toBeLessThan(bottom(settings().element()))
      expect(bottom(acceptTab().element())).toBeGreaterThan(top(settings().element()))
      expect(label().element().getBoundingClientRect().width).toBeGreaterThan(1)
      expectHeaderClickable()
    })

    it('takes a row of its own once the page gets too narrow for both', async () => {
      await visitPageAt(900)

      expectRowOfItsOwn()

      // As far from the header as from the windows below it.
      const toolbar = acceptTab().element().parentElement!.parentElement!

      expect(top(toolbar) - bottom(settings().element())).toBeCloseTo(16, 0)
      expect(label().element().getBoundingClientRect().width).toBeGreaterThan(1)
      expectHeaderClickable()
    })

    it('keeps the labels down to the width the page has next to an open sidebar', async () => {
      await visitPageAt(750)

      expectRowOfItsOwn()
      expect(label().element().getBoundingClientRect().width).toBeGreaterThan(1)
    })

    it('shows icons in place of the labels over the whole width of a narrow page', async () => {
      await visitPageAt(600)

      // Still there for a screen reader.
      await expect
        .poll(() => label().element().getBoundingClientRect().width)
        .toBeLessThanOrEqual(1)

      const first = acceptTab().element().getBoundingClientRect()
      const last = agentsTrigger().element().getBoundingClientRect()

      expect(last.left - first.right).toBeGreaterThan(300)
      expectRowOfItsOwn()
      expectHeaderClickable()
    })

    it('keeps the empty page below it in the middle of a narrow page', async () => {
      await visitPageAt(600)

      const heading = page.getByRole('heading', { name: 'No waiting customers' })

      await expect.element(heading).toBeVisible()
      expectInView(heading.element())
      expect(top(heading.element())).toBeGreaterThan(bottom(acceptTab().element()))
    })

    describe('lists', () => {
      const triggers = ['Show waiting customers', 'Show active chat sessions', 'Show active agents']

      const openListAt = async (width: number, trigger: string) => {
        await page.viewport(width, 800)

        mockAgentState({
          waitingQueues: [{ topic: supportTopic, sessions: waitingSessions(2) }],
          runningSessions: [runningSession(3, colleague)],
          availableAgents: [currentAgent, colleague],
        })

        await visitPage()

        await page.getByRole('button', { name: trigger }).hover()

        const list = page.getByRole('region', { name: trigger })

        await expect.element(list).toBeVisible()

        return list
      }

      it.each(triggers)('keeps the list of "%s" inside a narrow window', async (trigger) => {
        const list = await openListAt(402, trigger)

        await expect
          .poll(() => list.element().getBoundingClientRect().right)
          .toBeLessThanOrEqual(window.innerWidth)

        expect(list.element().getBoundingClientRect().left).toBeGreaterThanOrEqual(0)
        await expect.element(list.getByRole('heading')).toBeVisible()
      })

      it('opens a list again with a click after it was closed under the pointer', async () => {
        const list = await openListAt(1000, 'Show active agents')

        await userEvent.keyboard('{Escape}')

        await expect.element(list).not.toBeInTheDocument()

        await page.getByRole('button', { name: 'Show active agents' }).click()

        await expect.element(list).toBeVisible()
      })

      it('keeps the arrow of a moved list at its trigger', async () => {
        const list = await openListAt(402, 'Show active chat sessions')

        const trigger = page.getByRole('button', { name: 'Show active chat sessions' }).element()
        const arrow = list.element().lastElementChild!

        const centre = () => {
          const { left, right } = arrow.getBoundingClientRect()

          return (left + right) / 2
        }

        await expect.poll(() => list.element().getBoundingClientRect().left).toBeCloseTo(8, 0)
        await expect.poll(centre).toBeGreaterThanOrEqual(trigger.getBoundingClientRect().left - 1)
        expect(centre()).toBeLessThanOrEqual(trigger.getBoundingClientRect().right + 1)
      })

      it('shows no heading where the toolbar shows the label, whatever the window width', async () => {
        const list = await openListAt(1000, 'Show active agents')

        await expect.element(page.getByText('Active agents').first()).toBeVisible()
        await expect.element(list.getByRole('heading')).not.toBeInTheDocument()
      })

      it('keeps a list off the sidebar next to the main content', async () => {
        const mainContent = document.createElement('div')

        mainContent.id = 'main-content'
        mainContent.style.cssText = 'position: fixed; inset: 0 0 0 700px; pointer-events: none;'
        document.body.append(mainContent)
        onTestFinished(() => mainContent.remove())

        const list = await openListAt(1000, 'Show active chat sessions')

        await expect.poll(() => list.element().getBoundingClientRect().left).toBeCloseTo(708, 0)
      })

      it('keeps an open list inside the window while it is resized', async () => {
        await page.viewport(1000, 800)

        mockAgentState({
          waitingQueues: [{ topic: supportTopic, sessions: waitingSessions(2) }],
          runningSessions: [runningSession(3, colleague)],
          availableAgents: [currentAgent, colleague],
        })

        await visitPage()

        const trigger = page.getByRole('button', { name: 'Show active chat sessions' })

        ;(trigger.element() as HTMLElement).focus()
        await userEvent.keyboard(' ')

        const list = page.getByRole('region', { name: 'Show active chat sessions' })

        await expect.element(list).toBeVisible()

        await page.viewport(402, 800)

        await expect
          .poll(() => list.element().getBoundingClientRect().right)
          .toBeLessThanOrEqual(window.innerWidth)

        expect(list.element().getBoundingClientRect().left).toBeGreaterThanOrEqual(0)
      })

      it('keeps an open list inside the window while its content gets wider', async () => {
        const list = await openListAt(600, 'Show waiting customers')

        const heading = list.getByRole('heading').element() as HTMLElement

        heading.style.minWidth = '520px'

        await expect.poll(() => list.element().getBoundingClientRect().width).toBeGreaterThan(520)
        await expect
          .poll(() => list.element().getBoundingClientRect().right)
          .toBeLessThanOrEqual(window.innerWidth)
      })

      // Up to the width from which the main content has the room for them next to any sidebar.
      it.each([402, 1000])(
        'shows the parts of a chat session below each other in a window of %ipx',
        async (width) => {
          const list = await openListAt(width, 'Show active chat sessions')

          const agent = list.getByText('Other Agent').element()
          const location = list.getByText('Berlin, Germany').element()

          expect(top(agent)).toBeGreaterThanOrEqual(bottom(location))
        },
      )

      it('shows the parts of a chat session next to each other in a wide window', async () => {
        const list = await openListAt(1280, 'Show active chat sessions')

        const agent = list.getByText('Other Agent').element()
        const location = list.getByText('Berlin, Germany').element()

        expect(top(agent)).toBeLessThan(bottom(location))
        expect(agent.getBoundingClientRect().left).toBeGreaterThan(
          location.getBoundingClientRect().right,
        )
        await expect.element(list.getByRole('heading')).not.toBeInTheDocument()
      })
    })
  })
})
