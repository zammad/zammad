// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import '#tests/graphql/builders/mocks.ts'

import { flushPromises } from '@vue/test-utils'
import { defineComponent, h, KeepAlive, ref, toRef } from 'vue'

import renderComponent, { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { waitFor } from '#tests/support/vitest-wrapper.ts'

import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { errorOptions } from '#shared/router/error.ts'
import { GraphQLErrorTypes } from '#shared/types/error.ts'

import {
  mockKnowledgeBaseAnswerQuery,
  mockKnowledgeBaseAnswerQueryError,
  waitForKnowledgeBaseAnswerQueryCalls,
} from '#desktop/entities/knowledge-base/graphql/queries/knowledgeBaseAnswer.mocks.ts'
import { mockKnowledgeBaseAnswersQuery } from '#desktop/entities/knowledge-base/graphql/queries/knowledgeBaseAnswers.mocks.ts'
import { mockKnowledgeBaseCategorySubcategoriesQuery } from '#desktop/entities/knowledge-base/graphql/queries/knowledgeBaseCategorySubcategories.mocks.ts'
import { getKnowledgeBaseAnswerUpdatesSubscriptionHandler } from '#desktop/entities/knowledge-base/graphql/subscriptions/knowledgeBaseAnswerUpdates.mocks.ts'
import { getKnowledgeBaseContentUpdatesSubscriptionHandler } from '#desktop/entities/knowledge-base/graphql/subscriptions/knowledgeBaseContentUpdates.mocks.ts'
import { useKnowledgeBaseStore } from '#desktop/entities/knowledge-base/stores/knowledgeBase.ts'

import { useKnowledgeBaseAnswer } from '../useKnowledgeBaseAnswer.ts'
import { useKnowledgeBaseAnswers } from '../useKnowledgeBaseAnswers.ts'
import { useKnowledgeBaseCategorySubcategories } from '../useKnowledgeBaseCategorySubcategories.ts'

const KB_ID = convertToGraphQLId('KnowledgeBase', 1)
const ANSWER_ID = convertToGraphQLId('KnowledgeBase::Answer', 5)
const PREVIOUS_ANSWER_ID = convertToGraphQLId('KnowledgeBase::Answer', 4)
const NEXT_ANSWER_ID = convertToGraphQLId('KnowledgeBase::Answer', 6)
const CATEGORY_ID = convertToGraphQLId('KnowledgeBase::Category', 1)
const ANCESTOR_CATEGORY_ID = convertToGraphQLId('KnowledgeBase::Category', 2)
const UNRELATED_CATEGORY_ID = convertToGraphQLId('KnowledgeBase::Category', 99)

const routerRoutes = [
  { name: 'Dashboard', path: '/', component: { template: '<div />' } },
  {
    name: 'KnowledgeBaseBrowse',
    path: '/knowledge-base/locale/:localeCode?',
    component: { template: '<div />' },
  },
  {
    name: 'KnowledgeBaseAnswer',
    path: '/knowledge-base/locale/:localeCode/answer/:answerInternalId(\\d+)',
    component: { template: '<div />' },
  },
  { name: 'ErrorTab', path: '/error', component: { template: '<div />' } },
]

let api: ReturnType<typeof useKnowledgeBaseAnswer>

// eslint-disable-next-line vue/one-component-per-file
const TestComponent = defineComponent({
  props: {
    answerId: { type: String, default: undefined },
    locale: { type: String, default: undefined },
    redirectOnAccessError: { type: Boolean, default: undefined },
    withBodyForEditing: { type: Boolean, default: undefined },
    withNavigation: { type: Boolean, default: undefined },
  },
  setup(props) {
    api = useKnowledgeBaseAnswer({
      answerId: toRef(props, 'answerId'),
      locale: toRef(props, 'locale'),
      redirectOnAccessError: props.redirectOnAccessError,
      withBodyForEditing: props.withBodyForEditing,
      withNavigation: props.withNavigation,
    })
    return () => null
  },
})

const mountComposable = (
  props: {
    answerId?: string
    locale?: string
    redirectOnAccessError?: boolean
    withBodyForEditing?: boolean
    withNavigation?: boolean
  } = {},
) => renderComponent(TestComponent, { props, router: true, routerRoutes })

// The same, but inside a KeepAlive the way the layout mounts the knowledge base, so an example
//   can put the reader in the background the user leaving it does.
const mountKeptAlive = (props: { answerId?: string; locale?: string } = {}) => {
  const shown = ref(true)

  renderComponent(
    { setup: () => () => h(KeepAlive, null, [shown.value ? h(TestComponent, props) : null]) },
    { router: true, routerRoutes },
  )

  return {
    sendToBackground: async () => {
      shown.value = false
      await flushPromises()
    },
    bringToForeground: async () => {
      shown.value = true
      await flushPromises()
    },
  }
}

// The two listing queries of the browse page an answer is opened from, run for real so they leave
//   behind exactly the cache entries that page leaves behind - the category's own pre-info and one
//   per listed answer. Seeding the fragments by hand would prove only that the reads compose, not
//   that anything actually writes what they ask for.
// What the browse page of a category asks for: the category's own pre-info and one listed answer.
const mockCategoryListing = ({
  categoryId,
  categoryTitle,
  answerId,
  answerTitle,
  translationId,
  editor = true,
}: {
  categoryId: string
  categoryTitle: string
  answerId: string
  answerTitle: string
  translationId: number
  editor?: boolean
}) => {
  mockKnowledgeBaseCategorySubcategoriesQuery({
    knowledgeBaseCategorySubcategories: {
      category: {
        id: categoryId,
        directAnswerCount: 1,
        directSubcategoryCount: 0,
        breadcrumb: [{ id: categoryId, translation: { title: categoryTitle } }],
        // Stated in full, never left to the automocker: a generated flag differs from run to run.
        policy: {
          update: editor,
          destroy: editor,
          createSubcategory: editor,
          createAnswer: editor,
          updateAnswer: editor,
          destroyAnswer: editor,
        },
      },
      subcategories: [],
    },
  })

  mockKnowledgeBaseAnswersQuery({
    knowledgeBaseAnswers: {
      totalCount: 1,
      edges: [
        {
          node: {
            id: answerId,
            category: { id: categoryId },
            translation: {
              id: convertToGraphQLId('KnowledgeBase::Answer::Translation', translationId),
              title: answerTitle,
            },
          },
        },
      ],
      pageInfo: { endCursor: null, hasNextPage: false },
    },
  })
}

const browseCategory = async (categoryId = CATEGORY_ID) => {
  // eslint-disable-next-line vue/one-component-per-file
  const CategoryPage = defineComponent({
    setup() {
      useKnowledgeBaseCategorySubcategories({
        categoryId: ref(categoryId),
        locale: ref('en-us'),
      })
      useKnowledgeBaseAnswers({
        categoryId: ref(categoryId),
        locale: ref('en-us'),
      })
      return () => null
    },
  })

  renderComponent(CategoryPage, { router: true, routerRoutes })

  await flushPromises()
}

const browseCategoryAnswersFirst = async () => {
  const showCategorySubcategories = ref(false)

  // eslint-disable-next-line vue/one-component-per-file
  const CategorySubcategories = defineComponent({
    setup() {
      useKnowledgeBaseCategorySubcategories({
        categoryId: ref(CATEGORY_ID),
        locale: ref('en-us'),
      })
      return () => null
    },
  })

  // eslint-disable-next-line vue/one-component-per-file
  const CategoryPage = defineComponent({
    setup() {
      useKnowledgeBaseAnswers({
        categoryId: ref(CATEGORY_ID),
        locale: ref('en-us'),
      })
      return () => (showCategorySubcategories.value ? h(CategorySubcategories) : null)
    },
  })

  renderComponent(CategoryPage, { router: true, routerRoutes })
  await flushPromises()

  return async () => {
    showCategorySubcategories.value = true
    await flushPromises()
  }
}

// The content-updates subscription is only active while a locale is browsed, so
//   put the router on a localized knowledge base route before emitting a ping.
const triggerContentUpdate = async (affectedCategoryIds: string[]) => {
  await getTestRouter().push('/knowledge-base/locale/en-us/answer/5')
  await flushPromises()

  const handler = await waitFor(() => {
    const subscription = getKnowledgeBaseContentUpdatesSubscriptionHandler()
    expect(subscription).toBeTruthy()
    return subscription
  })

  await handler.trigger({
    knowledgeBaseContentUpdates: {
      knowledgeBase: { id: KB_ID },
      affectedCategoryIds,
    },
  })
}

// The default answer factory nulls `navigation` to break the answer -> navigation
//   -> answer cycle, so a fixture has to supply it to exercise the neighbours.
const mockAnswerWithNavigation = (totalCount: number) =>
  mockKnowledgeBaseAnswerQuery({
    knowledgeBaseAnswer: {
      id: ANSWER_ID,
      category: {
        id: CATEGORY_ID,
        breadcrumb: [{ id: CATEGORY_ID, translation: { title: 'Support' } }],
      },
      translation: {
        id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 1),
        title: 'Some Answer',
        navigation: {
          index: 2,
          totalCount,
          previousAnswer: {
            id: PREVIOUS_ANSWER_ID,
            translation: {
              id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 4),
              title: 'Previous Answer',
            },
          },
          nextAnswer: {
            id: NEXT_ANSWER_ID,
            translation: {
              id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 6),
              title: 'Next Answer',
            },
          },
        },
      },
    },
  })

describe('useKnowledgeBaseAnswer', () => {
  beforeEach(() => {
    mockKnowledgeBaseAnswerQuery({
      knowledgeBaseAnswer: {
        id: ANSWER_ID,
        category: {
          id: CATEGORY_ID,
          breadcrumb: [{ id: CATEGORY_ID, translation: { title: 'Support' } }],
        },
        translation: {
          id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 1),
          title: 'Some Answer',
        },
      },
    })
  })

  it('exposes the answer from the query result', async () => {
    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    expect(api.answer.value?.translation?.title).toBe('Some Answer')
  })

  // The baseline useKnowledgeBaseAnswerConcurrentChange measures a foreign change against, so it
  //   must only ever be true for what the server actually said: the app queries
  //   `cache-and-network`, and a cached answer that no round trip has confirmed is exactly what
  //   must not become that baseline.
  describe('answerConfirmed', () => {
    it('is false until the server has answered', () => {
      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

      expect(api.answerConfirmed.value).toBe(false)
    })

    it('is true once it has', async () => {
      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
      await flushPromises()

      expect(api.answerConfirmed.value).toBe(true)
    })

    // A cached answer whose refresh fails: Apollo keeps serving the cache entry and reports
    //   `loading: false`, so settlement alone would confirm an answer nobody has confirmed - and
    //   the next successful refresh would then look like somebody else's change. Reached here by a
    //   failed refetch; a reopened tab whose first refresh fails lands in the very same state.
    it('goes back to false when a refresh of the cached answer fails', async () => {
      mountComposable({ answerId: ANSWER_ID, locale: 'en-us', redirectOnAccessError: false })
      await flushPromises()

      expect(api.answerConfirmed.value, 'confirmed by the first result').toBe(true)

      mockKnowledgeBaseAnswerQueryError('Nope', { type: GraphQLErrorTypes.NetworkError })

      await triggerContentUpdate([CATEGORY_ID])
      await flushPromises()

      expect(api.answer.value?.translation?.title, 'still served from the cache').toBe(
        'Some Answer',
      )
      expect(api.knowledgeBaseAnswerQuery.operationError().value?.message).toBe('Nope')
      expect(api.answerConfirmed.value).toBe(false)
    })
  })

  // The header of an answer opened from the category that lists it renders before the answer's own
  //   query resolves: the listed answer and its category are both in the cache already. Anything
  //   short of that put a skeleton in the top bar for one round trip, which collapsed the header
  //   to the loader's own height and grew it back again.
  describe('the cached header', () => {
    beforeEach(() => {
      mockCategoryListing({
        categoryId: CATEGORY_ID,
        categoryTitle: 'Support',
        answerId: ANSWER_ID,
        answerTitle: 'Some Answer',
        translationId: 1,
      })
    })

    it('opens the header from the cache while the answer query is still out', async () => {
      await browseCategory()

      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

      // Nothing is flushed in between, so what is in hand now can only have come from the cache.
      expect(api.headerLoading.value).toBe(false)
      expect(api.cachedHeader.value?.id).toBe(ANSWER_ID)
      expect(api.cachedHeader.value?.translation?.title).toBe('Some Answer')
      expect(api.cachedHeader.value?.breadcrumb.map((item) => item.translation?.title)).toEqual([
        'Support',
      ])
    })

    // What decides between the editor's warning and the reader's note about a missing translation,
    //   before the answer brings its own policy.
    it.each([true, false])(
      'says from the cached category policy whether the answer may be edited (%s)',
      async (editor) => {
        mockCategoryListing({
          categoryId: CATEGORY_ID,
          categoryTitle: 'Support',
          answerId: ANSWER_ID,
          answerTitle: 'Some Answer',
          translationId: 1,
          editor,
        })

        await browseCategory()

        mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

        expect(api.cachedHeader.value?.canEdit).toBe(editor)
      },
    )

    // An answer query caches the breadcrumb of the category, but no policy of it - so the header
    //   still opens from the cache, and leaves the question open.
    it('leaves it open when nothing has cached the category policy', async () => {
      mockAnswerWithNavigation(1)

      const view = mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
      await flushPromises()

      view.unmount()

      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

      expect(api.cachedHeader.value?.id).toBe(ANSWER_ID)
      expect(api.cachedHeader.value?.canEdit).toBeUndefined()
    })

    // A field is cached per argument it was asked with, so a read in another locale finds an entry
    //   nothing ever wrote - and a half-filled header is one more interim state, not one less.
    it('does not open the header from another locale than the one that wrote it', async () => {
      await browseCategory()

      mountComposable({ answerId: ANSWER_ID, locale: 'de-de' })

      expect(api.cachedHeader.value).toBeUndefined()
      expect(api.headerLoading.value).toBe(true)
    })

    // Reached without passing the category listing - a deep link, a search hit in a category
    //   nobody has browsed. The answer may well be cached, its category's breadcrumb is not, and a
    //   title above an empty breadcrumb would be exactly the kind of frame this removes.
    it('skeletons the header when the category it names is not cached', async () => {
      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

      expect(api.cachedHeader.value).toBeUndefined()
      expect(api.headerLoading.value).toBe(true)
    })

    it('reacts when the category breadcrumb is cached after the answer listing', async () => {
      const loadCategorySubcategories = await browseCategoryAnswersFirst()

      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })

      expect(api.cachedHeader.value).toBeUndefined()
      expect(api.headerLoading.value).toBe(true)

      await loadCategorySubcategories()

      expect(api.cachedHeader.value?.id).toBe(ANSWER_ID)
      expect(api.cachedHeader.value?.breadcrumb.map((item) => item.translation?.title)).toEqual([
        'Support',
      ])
      expect(api.headerLoading.value).toBe(false)
    })

    it('hands over to the loaded answer once it arrives', async () => {
      await browseCategory()

      mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
      await flushPromises()

      expect(api.headerLoading.value).toBe(false)
      expect(api.answer.value?.translation?.title).toBe('Some Answer')
    })

    // The section keeps one reader mounted across answers, so the header follows the id it is
    //   given and drops what it showed when the next answer is not cached.
    it('follows a change of the answer id', async () => {
      await browseCategory()

      const view = mountComposable({ answerId: ANSWER_ID, locale: 'en-us', withNavigation: false })
      expect(api.cachedHeader.value?.translation?.title).toBe('Some Answer')

      await view.rerender({ answerId: NEXT_ANSWER_ID })
      expect(api.cachedHeader.value).toBeUndefined()

      await view.rerender({ answerId: ANSWER_ID })
      expect(api.cachedHeader.value?.translation?.title).toBe('Some Answer')
    })

    // The breadcrumb is read by the category the answer names, so it has to move with the answer.
    it('follows a change to a cached answer of another category', async () => {
      await browseCategory()

      mockCategoryListing({
        categoryId: ANCESTOR_CATEGORY_ID,
        categoryTitle: 'Billing',
        answerId: NEXT_ANSWER_ID,
        answerTitle: 'Next Answer',
        translationId: 6,
      })
      await browseCategory(ANCESTOR_CATEGORY_ID)

      const view = mountComposable({ answerId: ANSWER_ID, locale: 'en-us', withNavigation: false })
      expect(api.cachedHeader.value?.breadcrumb.map((item) => item.translation?.title)).toEqual([
        'Support',
      ])

      await view.rerender({ answerId: NEXT_ANSWER_ID })
      expect(api.cachedHeader.value?.translation?.title).toBe('Next Answer')
      expect(api.cachedHeader.value?.breadcrumb.map((item) => item.translation?.title)).toEqual([
        'Billing',
      ])
    })
  })

  it('does not query without an answer id', async () => {
    mountComposable({ answerId: undefined, locale: 'en-us' })
    await flushPromises()

    expect(api.answer.value).toBeUndefined()
  })

  it('prefetches both neighbours with the query the stepper will navigate to', async () => {
    mockAnswerWithNavigation(17)

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    const calls = await waitForKnowledgeBaseAnswerQueryCalls()

    // Same operation and same variables the stepper's route change produces —
    //   that identity is what lets the next view render straight from the cache.
    expect(calls.map((call) => call.variables)).toEqual(
      expect.arrayContaining([
        {
          answerId: PREVIOUS_ANSWER_ID,
          locale: 'en-us',
          withBodyForEditing: false,
          withNavigation: true,
        },
        {
          answerId: NEXT_ANSWER_ID,
          locale: 'en-us',
          withBodyForEditing: false,
          withNavigation: true,
        },
      ]),
    )
  })

  // Every variable is inherited, not hardcoded: a prefetch that asked for a different field set
  //   than the view it warms would be a different operation and miss the cache entirely.
  it('prefetches the neighbours with the same field set it was asked for', async () => {
    mockAnswerWithNavigation(17)

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us', withBodyForEditing: true })
    await flushPromises()

    const calls = await waitForKnowledgeBaseAnswerQueryCalls()

    expect(calls.map((call) => call.variables)).toEqual(
      expect.arrayContaining([
        {
          answerId: PREVIOUS_ANSWER_ID,
          locale: 'en-us',
          withBodyForEditing: true,
          withNavigation: true,
        },
        {
          answerId: NEXT_ANSWER_ID,
          locale: 'en-us',
          withBodyForEditing: true,
          withNavigation: true,
        },
      ]),
    )
  })

  // A caller without the navigation has no stepper to warm the neighbours for - and, not having
  //   asked for it, does not even know who they are. That is the edit view.
  it('does not prefetch neighbours without the navigation', async () => {
    mockAnswerWithNavigation(17)

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us', withNavigation: false })
    await flushPromises()

    expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(1)
  })

  it('does not prefetch neighbours in a single-answer category', async () => {
    // Navigation wraps both neighbours back to the answer itself here.
    mockAnswerWithNavigation(1)

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(1)
  })

  it('refetches when a content update affects the answer category', async () => {
    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    await triggerContentUpdate([CATEGORY_ID])

    await waitFor(async () => {
      expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(2)
    })
  })

  it('refetches when a content update affects an ancestor in the breadcrumb', async () => {
    // Renaming/moving an ancestor doesn't touch the answer's direct category
    //   id, but it does change the breadcrumb rendered for this answer.
    mockKnowledgeBaseAnswerQuery({
      knowledgeBaseAnswer: {
        id: ANSWER_ID,
        translation: {
          id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 1),
          title: 'Some Answer',
        },
        category: {
          id: CATEGORY_ID,
          breadcrumb: [
            { id: ANCESTOR_CATEGORY_ID, translation: { title: 'Parent' } },
            { id: CATEGORY_ID, translation: { title: 'Support' } },
          ],
        },
      },
    })

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    await triggerContentUpdate([ANCESTOR_CATEGORY_ID])

    await waitFor(async () => {
      expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(2)
    })
  })

  it('refetches on a knowledge-base-wide content update', async () => {
    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    await triggerContentUpdate([])

    await waitFor(async () => {
      expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(2)
    })
  })

  it('does not refetch for a content update in another category', async () => {
    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    await triggerContentUpdate([UNRELATED_CATEGORY_ID])
    await flushPromises()

    expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(1)
  })

  it('pushes an answer update straight into the cache without refetching', async () => {
    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    const handler = await waitFor(() => {
      const subscription = getKnowledgeBaseAnswerUpdatesSubscriptionHandler()
      expect(subscription).toBeTruthy()
      return subscription
    })

    await handler.trigger({
      knowledgeBaseAnswerUpdates: {
        answer: {
          id: ANSWER_ID,
          translation: {
            id: convertToGraphQLId('KnowledgeBase::Answer::Translation', 1),
            title: 'Edited Title',
          },
        },
      },
    })

    expect(api.answer.value?.translation?.title).toBe('Edited Title')
    expect(await waitForKnowledgeBaseAnswerQueryCalls()).toHaveLength(1)
  })

  it('routes to the not-found page with a link back to the knowledge base when forbidden', async () => {
    mockKnowledgeBaseAnswerQueryError('Forbidden', { type: GraphQLErrorTypes.Forbidden })

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    expect(getTestRouter().currentRoute.value.name).toBe('ErrorTab')
    // Locale-less target: the section entry guard resolves the user's preferred
    //   locale, rather than the forbidden answer's locale.
    expect(errorOptions.value.backLink).toEqual({
      label: 'Go to knowledge base',
      link: { name: 'KnowledgeBaseBrowse', params: {} },
    })
  })

  it('forgets the forbidden path so the section entry does not loop back to it', async () => {
    mockKnowledgeBaseAnswerQueryError('Forbidden', { type: GraphQLErrorTypes.Forbidden })

    const store = useKnowledgeBaseStore()
    store.rememberPath('/knowledge-base/locale/en-us/answer/5')

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    expect(store.previousPath).toBe('')
  })

  // The edit route is a taskbar tab, whose own entity access already gates whether this
  //   composable's query ever runs with a forbidden/missing answer - there is nothing left for a
  //   race to redirect away from a second time. Checked through the same side effect the example
  //   above checks the opposite of (Pinia stores, unlike the test router, are reset between
  //   examples), rather than the router's own current route: `redirectToError` fires the
  //   navigation without awaiting it, so asserting on `currentRoute` here can observe a previous
  //   example's own (still-settling) redirect instead of this one.
  it('does not clear the remembered path when redirectOnAccessError is false', async () => {
    mockKnowledgeBaseAnswerQueryError('Forbidden', { type: GraphQLErrorTypes.Forbidden })

    const store = useKnowledgeBaseStore()
    store.rememberPath('/knowledge-base/locale/en-us/answer/5')

    mountComposable({ answerId: ANSWER_ID, locale: 'en-us', redirectOnAccessError: false })
    await flushPromises()

    expect(store.previousPath).toBe('/knowledge-base/locale/en-us/answer/5')
  })

  // The knowledge base is a permanent page, so a reader stays mounted in the layout's KeepAlive
  //   while the user is elsewhere. Redirecting from there pulls the page they are actually on to
  //   the error page - which is what a content update about a deleted answer would otherwise do.
  //   Checked through the remembered path for the reason the example above gives.
  it('does not redirect while it sits in the background', async () => {
    const store = useKnowledgeBaseStore()
    store.rememberPath('/knowledge-base/locale/en-us/answer/5')

    const { sendToBackground } = mountKeptAlive({ answerId: ANSWER_ID, locale: 'en-us' })
    await flushPromises()

    await sendToBackground()

    mockKnowledgeBaseAnswerQueryError('Record not found', {
      type: GraphQLErrorTypes.RecordNotFound,
    })
    await triggerContentUpdate([CATEGORY_ID])
    await flushPromises()

    expect(store.previousPath).toBe('/knowledge-base/locale/en-us/answer/5')
  })

  // The other half of that: the redirect is deferred rather than dropped, and nothing re-runs the
  //   query when the view comes back to find the answer gone a second time.
  it('redirects once it returns to the foreground', async () => {
    const store = useKnowledgeBaseStore()
    store.rememberPath('/knowledge-base/locale/en-us/answer/5')

    const { sendToBackground, bringToForeground } = mountKeptAlive({
      answerId: ANSWER_ID,
      locale: 'en-us',
    })
    await flushPromises()

    await sendToBackground()

    mockKnowledgeBaseAnswerQueryError('Record not found', {
      type: GraphQLErrorTypes.RecordNotFound,
    })
    await triggerContentUpdate([CATEGORY_ID])
    await flushPromises()

    await bringToForeground()

    expect(store.previousPath).toBe('')
  })
})
