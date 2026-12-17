// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getGraphQLMockCalls } from '#tests/graphql/builders/mocks.ts'
import { renderComponent } from '#tests/support/components/index.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import { AiAnalyticsUsageDocument } from '#shared/graphql/mutations/aiAnalyticsUsage.api.ts'
import { waitForAiAnalyticsUsageMutationCalls } from '#shared/graphql/mutations/aiAnalyticsUsage.mocks.ts'
import { EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { useTicketHistoryQuery } from '#desktop/pages/ticket/graphql/queries/ticketHistory.api.ts'
import { mockTicketHistoryQuery } from '#desktop/pages/ticket/graphql/queries/ticketHistory.mocks.ts'

import CommonHistoryFlyout from '../CommonHistoryFlyout.vue'

describe('CommonHistoryFlyout', () => {
  it('renders the history flyout with default title', () => {
    const ticketId = convertToGraphQLId('Ticket', 1)

    mockTicketHistoryQuery({
      ticketHistory: [],
    })

    const wrapper = renderComponent(CommonHistoryFlyout, {
      props: {
        name: 'test-history',
        type: EnumObjectManagerObjects.Ticket,
        query: () => useTicketHistoryQuery({ variables: { ticketId } }),
      },
      flyout: true,
      store: true,
      router: true,
    })

    expect(wrapper.getByRole('heading', { name: 'History', level: 2 })).toBeInTheDocument()
  })

  it('renders the history flyout with custom title', () => {
    const ticketId = convertToGraphQLId('Ticket', 1)

    mockTicketHistoryQuery({
      ticketHistory: [],
    })

    const wrapper = renderComponent(CommonHistoryFlyout, {
      props: {
        name: 'test-history',
        type: EnumObjectManagerObjects.Ticket,
        query: () => useTicketHistoryQuery({ variables: { ticketId } }),
        title: 'Custom History Title',
      },
      flyout: true,
      store: true,
      router: true,
    })

    expect(
      wrapper.getByRole('heading', { name: 'Custom History Title', level: 2 }),
    ).toBeInTheDocument()
  })

  it('renders the history entries', async () => {
    const ticketId = convertToGraphQLId('Ticket', 1)

    mockTicketHistoryQuery({
      ticketHistory: [
        {
          __typename: 'HistoryGroup',
          createdAt: '2021-09-29T14:00:00Z',
          records: [
            {
              __typename: 'HistoryRecord',
              events: [
                {
                  __typename: 'HistoryRecordEvent',
                  action: 'created',
                  createdAt: '2021-09-29T14:00:00Z',
                  object: {
                    __typename: 'Ticket',
                    id: ticketId,
                    internalId: 1,
                  },
                },
              ],
              issuer: {
                __typename: 'User',
                id: convertToGraphQLId('User', 2),
                internalId: 2,
                firstname: 'John',
                lastname: 'Doe',
                fullname: 'John Doe',
              },
            },
          ],
        },
      ],
    })

    const wrapper = renderComponent(CommonHistoryFlyout, {
      props: {
        name: 'test-history',
        type: EnumObjectManagerObjects.Ticket,
        query: () => useTicketHistoryQuery({ variables: { ticketId } }),
      },
      flyout: true,
      store: true,
    })

    await waitForNextTick()

    expect(wrapper.getByText('Created')).toBeInTheDocument()
    expect(wrapper.getByText('John Doe')).toBeInTheDocument()
  })

  describe('with changes of an AI agent', () => {
    const ticketId = convertToGraphQLId('Ticket', 1)
    const runId = convertToGraphQLId('AI::Analytics::Run', 1)

    const event = (attribute: string) => ({
      __typename: 'HistoryRecordEvent' as const,
      action: 'updated',
      createdAt: '2021-09-29T14:00:00Z',
      attribute,
      changes: { from: 'old', to: 'new' },
      object: { __typename: 'Ticket' as const, id: ticketId, internalId: 1 },
    })

    const userRecord = {
      __typename: 'HistoryRecord' as const,
      issuer: {
        __typename: 'User' as const,
        id: convertToGraphQLId('User', 2),
        internalId: 2,
        firstname: 'John',
        lastname: 'Doe',
        fullname: 'John Doe',
      },
      aiAgentExecution: null,
      events: [event('title')],
    }

    const execution = (
      values: {
        id?: string
        statedReason?: string | null
        userHasProvidedFeedback?: boolean
      } = {},
    ) => ({
      __typename: 'AIAgentExecution' as const,
      statedReason:
        values.statedReason === undefined ? 'The customer reports an outage.' : values.statedReason,
      analytics: {
        __typename: 'AIAnalyticsMetadata' as const,
        run: { __typename: 'AIAnalyticsRun' as const, id: values.id ?? runId },
        usage:
          values.userHasProvidedFeedback === undefined
            ? null
            : {
                __typename: 'AIAnalyticsUsage' as const,
                userHasProvidedFeedback: values.userHasProvidedFeedback,
              },
      },
    })

    const aiAgentRecord = (
      aiAgentExecution: ReturnType<typeof execution> | null,
      attributes = ['priority'],
    ) => ({
      __typename: 'HistoryRecord' as const,
      issuer: {
        __typename: 'AIAgent' as const,
        id: convertToGraphQLId('AI::Agent', 1),
        name: 'Ticket triage',
      },
      aiAgentExecution,
      events: attributes.map(event),
    })

    const deletedAIAgentRecord = (aiAgentExecution: ReturnType<typeof execution> | null) => ({
      ...aiAgentRecord(aiAgentExecution),
      issuer: { __typename: 'ObjectClass' as const, klass: 'AI::Agent', info: 'Ticket triage' },
    })

    const renderHistory = async (records: object[]) => {
      mockTicketHistoryQuery({
        ticketHistory: [{ __typename: 'HistoryGroup', createdAt: '2021-09-29T14:00:00Z', records }],
      })

      const wrapper = renderComponent(CommonHistoryFlyout, {
        props: {
          name: 'test-history',
          type: EnumObjectManagerObjects.Ticket,
          query: () => useTicketHistoryQuery({ variables: { ticketId } }),
        },
        flyout: true,
        store: true,
        form: true,
      })

      await waitForNextTick()

      return wrapper
    }

    // The resize handle of the flyout is a separator as well.
    const lines = (wrapper: Awaited<ReturnType<typeof renderHistory>>) =>
      wrapper.queryAllByRole('separator').filter((separator) => separator.tagName === 'HR')

    it('offers to explain the changes of an AI agent only', async () => {
      const wrapper = await renderHistory([userRecord, aiAgentRecord(execution())])

      expect(wrapper.getByText('AI agent: Ticket triage')).toBeInTheDocument()
      expect(wrapper.getAllByRole('button', { name: 'Explain' })).toHaveLength(1)
      expect(wrapper.queryByText('The customer reports an outage.')).not.toBeInTheDocument()
    })

    it('shows the AI agent avatar', async () => {
      const wrapper = await renderHistory([aiAgentRecord(execution())])

      expect(wrapper.getByLabelText('AI agent')).toBeInTheDocument()
    })

    it('sets the changes of an AI agent apart from other changes at the same time', async () => {
      const wrapper = await renderHistory([userRecord, aiAgentRecord(execution())])

      expect(lines(wrapper)).toHaveLength(1)
    })

    it('does not set the changes of an AI agent apart when they are alone at that time', async () => {
      const wrapper = await renderHistory([aiAgentRecord(execution())])

      expect(lines(wrapper)).toHaveLength(0)
    })

    it('shows the stated reason and the feedback without recording a usage', async () => {
      const wrapper = await renderHistory([aiAgentRecord(execution())])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      // The button is gone, so the focus has to move on to what it revealed.
      expect(wrapper.getByText('The customer reports an outage.').parentElement).toHaveFocus()
      expect(wrapper.getByText('Any feedback on this result?')).toBeInTheDocument()
      expect(wrapper.getByLabelText('Positive feedback')).toBeInTheDocument()
      expect(wrapper.getByLabelText('Negative feedback')).toBeInTheDocument()
      expect(wrapper.queryByRole('button', { name: 'Explain' })).not.toBeInTheDocument()

      await waitForNextTick()

      expect(getGraphQLMockCalls(AiAnalyticsUsageDocument)).toHaveLength(0)
    })

    it('rates the execution of the AI agent', async () => {
      const wrapper = await renderHistory([aiAgentRecord(execution())])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))
      await wrapper.events.click(wrapper.getByLabelText('Positive feedback'))

      const usageMutation = await waitForAiAnalyticsUsageMutationCalls()

      expect(usageMutation.at(-1)?.variables).toEqual({
        aiAnalyticsRunId: runId,
        input: { rating: true },
      })
      expect(await wrapper.findByText('Thank you for your feedback.')).toBeInTheDocument()
      expect(wrapper.queryByText('Any feedback on this result?')).not.toBeInTheDocument()
    })

    it('says so when the execution was rated earlier', async () => {
      const wrapper = await renderHistory([
        aiAgentRecord(execution({ userHasProvidedFeedback: true })),
      ])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      expect(
        wrapper.getByText('You have already provided feedback, thank you.'),
      ).toBeInTheDocument()
      expect(wrapper.queryByLabelText('Positive feedback')).not.toBeInTheDocument()
    })

    it('shows a message instead of a missing reason and still takes feedback', async () => {
      const wrapper = await renderHistory([aiAgentRecord(execution({ statedReason: null }))])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      expect(wrapper.getByText('No reason is available for this change.')).toBeInTheDocument()
      expect(wrapper.getByLabelText('Positive feedback')).toBeInTheDocument()
    })

    it('shows only the message for a change without a known execution', async () => {
      const wrapper = await renderHistory([aiAgentRecord(null)])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      expect(wrapper.getByText('No reason is available for this change.')).toBeInTheDocument()
      expect(wrapper.queryByLabelText('Positive feedback')).not.toBeInTheDocument()
      expect(
        wrapper.queryByText('Be sure to check AI-generated content for accuracy.', {
          exact: false,
        }),
      ).not.toBeInTheDocument()
    })

    it('explains the changes of a deleted AI agent', async () => {
      const wrapper = await renderHistory([deletedAIAgentRecord(execution())])

      expect(wrapper.getByText('AI agent: Ticket triage')).toBeInTheDocument()

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      expect(wrapper.getByText('The customer reports an outage.')).toBeInTheDocument()
      expect(wrapper.getByLabelText('Positive feedback')).toBeInTheDocument()
    })

    it('shows only the message for a deleted AI agent without a visible execution', async () => {
      const wrapper = await renderHistory([deletedAIAgentRecord(null)])

      await wrapper.events.click(wrapper.getByRole('button', { name: 'Explain' }))

      expect(wrapper.getByText('No reason is available for this change.')).toBeInTheDocument()
      expect(wrapper.queryByLabelText('Positive feedback')).not.toBeInTheDocument()
    })

    it('explains every execution on its own', async () => {
      const wrapper = await renderHistory([
        aiAgentRecord(execution({ statedReason: 'The customer reports an outage.' })),
        aiAgentRecord(
          execution({
            id: convertToGraphQLId('AI::Analytics::Run', 2),
            statedReason: 'The customer still owes information.',
          }),
          ['state', 'owner'],
        ),
      ])

      const buttons = wrapper.getAllByRole('button', { name: 'Explain' })

      expect(buttons).toHaveLength(2)
      expect(buttons[0]).toHaveAccessibleDescription(/priority/)
      expect(buttons[0]).not.toHaveAccessibleDescription(/state/)
      expect(buttons[1]).toHaveAccessibleDescription(/state.*owner/)

      await wrapper.events.click(buttons[1])

      expect(wrapper.getByText('The customer still owes information.')).toBeInTheDocument()
      expect(wrapper.queryByText('The customer reports an outage.')).not.toBeInTheDocument()
      expect(wrapper.getAllByRole('button', { name: 'Explain' })).toHaveLength(1)
    })
  })
})
