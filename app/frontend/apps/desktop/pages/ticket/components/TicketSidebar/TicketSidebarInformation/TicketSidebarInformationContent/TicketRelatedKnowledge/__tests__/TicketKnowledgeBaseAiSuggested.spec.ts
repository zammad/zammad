// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed } from 'vue'

import renderComponent from '#tests/support/components/renderComponent.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { EnumKnowledgeBaseVisibility } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import {
  mockLinkAddMutation,
  waitForLinkAddMutationCalls,
} from '#desktop/entities/link/graphql/mutations/linkAdd.mocks.ts'
import { mockLinkListQuery } from '#desktop/entities/link/graphql/queries/linkList.mocks.ts'
import TicketKnowledgeBaseAiSuggested, {
  type Props,
} from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarInformation/TicketSidebarInformationContent/TicketRelatedKnowledge/TicketKnowledgeBaseAiSuggested.vue'
import { TICKET_KEY } from '#desktop/pages/ticket/composables/useTicketInformation.ts'

import type { RelatedAnswer } from '../types.ts'

const ticketId = convertToGraphQLId('Ticket', 1)

const TARGET_TYPE = 'KnowledgeBase::Answer::Translation'

const renderSuggestions = (props: Partial<Props> = {}) =>
  renderComponent(TicketKnowledgeBaseAiSuggested, {
    props: {
      targetType: TARGET_TYPE,
      answers: [],
      loading: false,
      pending: false,
      hasError: false,
      errorDetail: null,
      isTicketEditable: true,
      canInsertAnswer: false,
      showRelevanceScore: false,
      ...props,
    },
    provide: [
      [
        TICKET_KEY,
        {
          ticket: computed(() => ({ id: ticketId })),
          ticketId: computed(() => ticketId),
          ticketInternalId: computed(() => 1),
        },
      ],
    ],
    router: true,
    // The answer popover links to the category route; the trigger itself links to the answer route.
    routerRoutes: [
      { path: '/', name: 'Root', component: { template: '<div />' } },
      {
        path: '/knowledge-base/:localeCode/category/:categoryInternalId',
        name: 'KnowledgeBaseCategory',
        component: { template: '<div />' },
      },
      {
        path: '/knowledge-base/locale/:localeCode/answer/:answerInternalId',
        name: 'KnowledgeBaseAnswer',
        component: { template: '<div />' },
      },
      // Answer links leaving the app (the public answer page) resolve to the catch-all, like they
      //   do in the real router.
      { path: '/:pathMatch(.*)*', name: 'Error', component: { template: '<div />' } },
    ],
    store: true,
  })

const relatedAnswer = (id: number, title: string, score = 90): RelatedAnswer => ({
  __typename: 'TicketAIRelatedKnowledgeBaseAnswer',
  score,
  translation: {
    __typename: 'KnowledgeBaseAnswerTranslation',
    id: convertToGraphQLId('KnowledgeBase::Answer::Translation', id),
    title,
    maybeLocale: null,
    visibility: EnumKnowledgeBaseVisibility.Published,
    categoryTreeTranslation: [
      {
        __typename: 'KnowledgeBaseCategoryTranslation',
        id: convertToGraphQLId('KnowledgeBase::Category::Translation', 1),
        title: 'Account',
      },
    ],
    content: {
      __typename: 'KnowledgeBaseAnswerTranslationContent',
      id: convertToGraphQLId('KnowledgeBase::Answer::Translation::Content', id),
      bodyExcerpt: null,
    },
    answer: {
      __typename: 'KnowledgeBaseAnswer',
      id: convertToGraphQLId('KnowledgeBase::Answer', id),
      archivedAt: null,
      publishedAt: null,
      internalAt: null,
      tags: null,
      category: {
        __typename: 'KnowledgeBaseCategory',
        id: convertToGraphQLId('KnowledgeBase::Category', 1),
      },
    },
    kbLocale: {
      __typename: 'KnowledgeBaseLocale',
      id: convertToGraphQLId('KnowledgeBase::Locale', 1),
      systemLocale: {
        __typename: 'Locale',
        id: convertToGraphQLId('Locale', 'en-us'),
        locale: 'en-us',
        name: 'English',
      },
    },
  },
})

describe('TicketKnowledgeBaseAiSuggested', () => {
  beforeEach(() => {
    // The link action reads/writes the ticket's link list cache.
    mockLinkListQuery({ linkList: [] })

    // Knowledge base access decides where an answer link points to.
    mockPermissions(['ticket.agent', 'knowledge_base.reader'])
    // An answer link only reaches the knowledge base in Zammad while one is browsable, so the
    //   setting is as load-bearing as the permission - see getKnowledgeBaseAnswerLink.
    mockApplicationConfig({ kb_active: true })
  })

  it('renders the given answers as links', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password'), relatedAnswer(2, 'Update billing')],
    })

    expect(wrapper.getByText('Suggested')).toBeInTheDocument()
    expect(await wrapper.findByText('Reset your password')).toBeInTheDocument()
    expect(wrapper.getByText('Update billing')).toBeInTheDocument()

    expect(wrapper.getByText('Reset your password').closest('a')).toHaveAttribute(
      'href',
      '/desktop/knowledge-base/locale/en-us/answer/1',
    )
  })

  it('links to the public answer page when no knowledge base is browsable', async () => {
    mockPermissions(['ticket.agent'])

    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
    })

    // Suggested answers are published for them, so the public help site can show them - the answer
    //   view of the agent interface cannot.
    expect((await wrapper.findByText('Reset your password')).closest('a')).toHaveAttribute(
      'href',
      '/help/en-us/1/1',
    )
  })

  // The permission is not what decides this: a public knowledge base is browsable by anyone, so the
  //   answer route takes this agent just as it takes a customer. Sending them to the help site
  //   instead would push them out of Zammad for an answer they can read in it.
  it('links an agent without knowledge base permission to the answer inside Zammad while the knowledge base is public', async () => {
    mockPermissions(['ticket.agent'])
    mockApplicationConfig({ kb_active_publicly: true })

    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
    })

    expect((await wrapper.findByText('Reset your password')).closest('a')).toHaveAttribute(
      'href',
      '/desktop/knowledge-base/locale/en-us/answer/1',
    )
  })

  it('shows a waiting message while the suggestions are still being generated', async () => {
    const wrapper = renderSuggestions({ pending: true })

    expect(await wrapper.findByLabelText('Searching for related answers…')).toBeInTheDocument()
  })

  it('shows the error state with a retry button', async () => {
    const wrapper = renderSuggestions({
      hasError: true,
      errorDetail: 'boom',
    })

    expect(await wrapper.findByText(/The suggestions could not be generated/)).toBeInTheDocument()
    expect(wrapper.getByText('API server error: boom')).toBeInTheDocument()
    expect(wrapper.getByRole('button', { name: 'Retry' })).toBeInTheDocument()
  })

  it('emits retry when the retry button is clicked', async () => {
    const wrapper = renderSuggestions({ hasError: true })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Retry' }))

    expect(wrapper.emitted('retry')).toBeTruthy()
  })

  it('shows an empty message when there are no suggestions', async () => {
    const wrapper = renderSuggestions()

    expect(await wrapper.findByText('No suggestions.')).toBeInTheDocument()
  })

  it('links a suggested answer when its link action is clicked', async () => {
    mockLinkAddMutation({ linkAdd: { link: null, errors: null } })

    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
    })

    await wrapper.events.click(
      await wrapper.findByRole('button', { name: 'Link knowledge base answer' }),
    )

    const calls = await waitForLinkAddMutationCalls()
    expect(calls.at(-1)?.variables).toEqual({
      input: {
        sourceId: convertToGraphQLId('KnowledgeBase::Answer::Translation', 1),
        targetId: ticketId,
        type: 'normal',
      },
    })
  })

  it('hides the link action when the ticket is not editable', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
      isTicketEditable: false,
    })

    await wrapper.findByText('Reset your password')

    expect(
      wrapper.queryByRole('button', { name: 'Link knowledge base answer' }),
    ).not.toBeInTheDocument()
  })

  it('requests the insert of a suggested answer while an article is being written', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
      canInsertAnswer: true,
    })

    await wrapper.events.click(
      await wrapper.findByRole('button', { name: 'Insert knowledge base answer' }),
    )

    expect(wrapper.emitted('insert')).toEqual([
      [convertToGraphQLId('KnowledgeBase::Answer::Translation', 1)],
    ])
  })

  it('hides the insert action while no article is being written', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password')],
    })

    await wrapper.findByText('Reset your password')

    expect(
      wrapper.queryByRole('button', { name: 'Insert knowledge base answer' }),
    ).not.toBeInTheDocument()
    expect(wrapper.getByRole('button', { name: 'Link knowledge base answer' })).toBeInTheDocument()
  })

  it('shows the relevance score when the user has the right permissions', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password', 75)],
      showRelevanceScore: true,
    })

    await wrapper.findByText('Reset your password')

    expect(wrapper.getByText('75%')).toBeInTheDocument()
  })

  it('hides the relevance score when the user does not have the right permissions', async () => {
    const wrapper = renderSuggestions({
      answers: [relatedAnswer(1, 'Reset your password', 75)],
      showRelevanceScore: false,
    })

    await wrapper.findByText('Reset your password')

    expect(wrapper.queryByText('75%')).not.toBeInTheDocument()
  })
})
