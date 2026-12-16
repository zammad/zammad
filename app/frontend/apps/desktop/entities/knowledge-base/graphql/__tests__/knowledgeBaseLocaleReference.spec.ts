// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import createCache from '#shared/server/apollo/cache.ts'

import { KnowledgeBaseDocument } from '#desktop/entities/knowledge-base/graphql/queries/knowledgeBase.api.ts'
import { KnowledgeBaseCategorySubcategoriesDocument } from '#desktop/entities/knowledge-base/graphql/queries/knowledgeBaseCategorySubcategories.api.ts'

import type { DocumentNode } from 'graphql'

const KB_LOCALE_ID = convertToGraphQLId('KnowledgeBase::Locale', 1)
const LOCALE_ID = convertToGraphQLId('Locale', 1)
const variables = { locale: 'en-us' }

const systemLocale = { __typename: 'Locale', id: LOCALE_ID, locale: 'en-us', name: 'English' }

const knowledgeBaseData = {
  knowledgeBase: {
    __typename: 'KnowledgeBase',
    id: convertToGraphQLId('KnowledgeBase', 1),
    translation: {
      __typename: 'KnowledgeBaseTranslation',
      id: convertToGraphQLId('KnowledgeBase::Translation', 1),
      title: 'Help',
      footerNote: '',
    },
    iconset: 'FontAwesome',
    isPubliclyAvailable: true,
    isVisiblePublicly: true,
    categorySortingMode: 'manual',
    policy: { __typename: 'PolicyDefault', update: true },
    showFeedIcon: false,
    kbLocales: [{ __typename: 'KnowledgeBaseLocale', id: KB_LOCALE_ID, primary: true, systemLocale }],
    currentLocale: { __typename: 'KnowledgeBaseLocale', id: KB_LOCALE_ID, systemLocale },
  },
}

const subcategoriesData = {
  knowledgeBaseCategorySubcategories: {
    __typename: 'KnowledgeBaseCategorySubcategoriesPayload',
    category: null,
    subcategories: [
      {
        __typename: 'KnowledgeBaseCategory',
        id: convertToGraphQLId('KnowledgeBase::Category', 7),
        translation: {
          __typename: 'KnowledgeBaseCategoryTranslation',
          id: convertToGraphQLId('KnowledgeBase::Category::Translation', 7),
          title: 'Hardware',
          kbLocale: { __typename: 'KnowledgeBaseLocale', id: KB_LOCALE_ID, systemLocale },
        },
        categoryIcon: 'folder',
        visibility: 'published',
        answerCount: 3,
        subcategoryCount: 0,
        position: 0,
        isDeletable: true,
        policy: {
          __typename: 'PolicyDefault',
          update: true,
          destroy: true,
          createSubcategory: true,
          createAnswer: true,
          updateAnswer: true,
          destroyAnswer: true,
        },
        directAnswerCount: 3,
        directSubcategoryCount: 0,
        breadcrumb: [],
      },
    ],
  },
}

// A server response carries only what its document selects. Apollo keys an object by an `id` it
//   finds on the written data even when the document did not select it, so writing the fixture as
//   is would hide a missing selection.
const asSelectedBy = (query: DocumentNode, data: Record<string, unknown>) => {
  const scratch = createCache()
  scratch.writeQuery({ query, variables, data })
  return scratch.readQuery({ query, variables }) as Record<string, unknown>
}

describe('the knowledgeBase query after a category is opened', () => {
  it('stays complete and keeps its locales pointing at the full system locale', () => {
    const cache = createCache()

    cache.writeQuery({ query: KnowledgeBaseDocument, variables, data: knowledgeBaseData })
    cache.writeQuery({
      query: KnowledgeBaseCategorySubcategoriesDocument,
      variables,
      data: asSelectedBy(KnowledgeBaseCategorySubcategoriesDocument, subcategoriesData),
    })

    const { complete, result } = cache.diff<typeof knowledgeBaseData>({
      query: KnowledgeBaseDocument,
      variables,
      returnPartialData: true,
      optimistic: false,
    })

    expect(complete).toBe(true)
    expect(result?.knowledgeBase?.kbLocales?.[0]?.systemLocale).toEqual(systemLocale)
    expect(result?.knowledgeBase?.currentLocale?.systemLocale).toEqual(
      expect.objectContaining({ id: LOCALE_ID }),
    )
  })
})
