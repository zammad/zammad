// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import renderComponent from '#tests/support/components/renderComponent.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import {
  EnumKnowledgeBaseVisibility,
  type KnowledgeBaseAnswerTranslationFragment,
} from '#shared/graphql/types.ts'
import { convertToGraphQLId, getIdFromGraphQLId } from '#shared/graphql/utils.ts'

import TicketKnowledgeBaseLinks from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarInformation/TicketSidebarInformationContent/TicketRelatedKnowledge/TicketKnowledgeBaseLinks.vue'

const KNOWLEDGE_BASE_LOCALE = 'en-us'

// The popover the trigger wraps reads the full translation, so give it a complete
//   shape even though these tests only assert the trigger's link and icon.
const linkedAnswer = (
  id: number,
  title: string,
  visibility = EnumKnowledgeBaseVisibility.Published,
): KnowledgeBaseAnswerTranslationFragment => ({
  __typename: 'KnowledgeBaseAnswerTranslation',
  id: convertToGraphQLId('KnowledgeBase::Answer::Translation', id),
  title,
  maybeLocale: null,
  visibility,
  categoryTreeTranslation: [
    {
      __typename: 'KnowledgeBaseCategoryTranslation',
      id: convertToGraphQLId('KnowledgeBase::Category::Translation', id),
      title: 'Account',
    },
  ],
  content: {
    __typename: 'KnowledgeBaseAnswerTranslationContent',
    id: convertToGraphQLId('KnowledgeBase::Answer::Translation::Content', id),
    bodyExcerpt: `Excerpt for ${title}`,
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
      id: convertToGraphQLId('KnowledgeBase::Category', id),
    },
  },
  kbLocale: {
    __typename: 'KnowledgeBaseLocale',
    id: convertToGraphQLId('KnowledgeBase::Locale', 1),
    systemLocale: {
      __typename: 'Locale',
      id: convertToGraphQLId('Locale', KNOWLEDGE_BASE_LOCALE),
      locale: KNOWLEDGE_BASE_LOCALE,
      name: 'English',
    },
  },
})

const renderLinks = (
  linkedAnswers = [linkedAnswer(1, 'Reset your password')],
  isTicketEditable = true,
  canInsertAnswer = false,
  showAiSuggestedAnswers = false,
) =>
  renderComponent(TicketKnowledgeBaseLinks, {
    props: {
      linkedAnswers,
      isTicketEditable,
      canInsertAnswer,
      showAiSuggestedAnswers,
    },
    router: true,
    routerRoutes: [
      { path: '/', name: 'Root', component: { template: '<div />' } },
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

describe('TicketKnowledgeBaseLinks', () => {
  beforeEach(() => {
    // Knowledge base access decides where an answer link points to.
    mockPermissions(['ticket.agent', 'knowledge_base.reader'])
    // An answer link only reaches the knowledge base in Zammad while one is browsable, so the
    //   setting is as load-bearing as the permission - see getKnowledgeBaseAnswerLink.
    mockApplicationConfig({ kb_active: true })
  })

  it('renders every linked answer as a link with its visibility icon', async () => {
    const wrapper = renderLinks([
      linkedAnswer(1, 'Reset your password', EnumKnowledgeBaseVisibility.Published),
      linkedAnswer(2, 'Internal runbook', EnumKnowledgeBaseVisibility.Internal),
    ])

    const first = await wrapper.findByText('Reset your password')
    expect(first).toBeInTheDocument()
    expect(first.closest('a')).toHaveAttribute(
      'href',
      `/desktop/knowledge-base/locale/${KNOWLEDGE_BASE_LOCALE}/answer/${getIdFromGraphQLId(linkedAnswer(1, '').answer.id)}`,
    )

    expect(wrapper.getByIconName('kb-published')).toBeInTheDocument()
    expect(wrapper.getByIconName('kb-internal')).toBeInTheDocument()
  })

  it('titles the list while the suggestions are shown alongside it', () => {
    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')], true, false, true)

    expect(wrapper.getByText('Linked')).toBeInTheDocument()
  })

  // Without suggestions there is nothing to set the linked answers apart from.
  it('leaves the list untitled while no suggestions are shown', () => {
    const wrapper = renderLinks()

    expect(wrapper.queryByText('Linked')).not.toBeInTheDocument()
  })

  it('links to the public answer page when no knowledge base is browsable', async () => {
    mockPermissions(['ticket.agent'])

    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')])

    // Only published answers are linked for them (the backend scopes the link list), so the public
    //   help site can show them - the answer view of the agent interface cannot.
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

    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')])

    expect((await wrapper.findByText('Reset your password')).closest('a')).toHaveAttribute(
      'href',
      `/desktop/knowledge-base/locale/${KNOWLEDGE_BASE_LOCALE}/answer/${getIdFromGraphQLId(linkedAnswer(1, '').answer.id)}`,
    )
  })

  it('builds the link from the answer id, not the translation id', async () => {
    const translation = linkedAnswer(1, 'Reset your password')
    translation.answer.id = convertToGraphQLId('KnowledgeBase::Answer', 11)

    const wrapper = renderLinks([translation])

    const link = (await wrapper.findByText('Reset your password')).closest('a')
    expect(link).toHaveAttribute('href', expect.stringContaining('/answer/11'))
  })

  it('requests the unlink of an answer when its unlink action is clicked', async () => {
    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')])

    await wrapper.events.click(
      await wrapper.findByRole('button', { name: 'Unlink knowledge base answer' }),
    )

    // Removing the last link unmounts this component, so the mutation is the parent's job.
    expect(wrapper.emitted('unlink')).toEqual([
      [convertToGraphQLId('KnowledgeBase::Answer::Translation', 1)],
    ])
  })

  it('requests the insert of a linked answer while an article is being written', async () => {
    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')], true, true)

    await wrapper.events.click(
      await wrapper.findByRole('button', { name: 'Insert knowledge base answer' }),
    )

    expect(wrapper.emitted('insert')).toEqual([
      [convertToGraphQLId('KnowledgeBase::Answer::Translation', 1)],
    ])
  })

  it('hides the insert action while no article is being written', () => {
    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')])

    expect(
      wrapper.queryByRole('button', { name: 'Insert knowledge base answer' }),
    ).not.toBeInTheDocument()
    expect(
      wrapper.getByRole('button', { name: 'Unlink knowledge base answer' }),
    ).toBeInTheDocument()
  })

  it('hides the unlink action when the ticket is not editable', () => {
    const wrapper = renderLinks([linkedAnswer(1, 'Reset your password')], false)

    expect(
      wrapper.queryByRole('button', { name: 'Unlink knowledge base answer' }),
    ).not.toBeInTheDocument()
  })
})
