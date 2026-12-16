import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const KnowledgeBaseAnswerAttributesFragmentDoc = gql`
    fragment knowledgeBaseAnswerAttributes on KnowledgeBaseAnswer {
  ...knowledgeBaseAnswerPolicy
  ...knowledgeBaseAnswerPreInfo
  visibility
  visibilitySchedules {
    visibility
    scheduledAt
  }
  internalAt
  publishedAt
  archivedAt
  translation(locale: $locale) {
    id
    title
    content {
      id
      bodyWithUrls
      bodyForEditing @include(if: $withBodyForEditing)
    }
    editedAt
    editedBy {
      id
      firstname
      lastname
      fullname
    }
    navigation @include(if: $withNavigation) {
      index
      totalCount
      previousAnswer {
        id
        translation(locale: $locale) {
          id
          title
        }
      }
      nextAnswer {
        id
        translation(locale: $locale) {
          id
          title
        }
      }
    }
    kbLocale {
      id
      systemLocale {
        id
        locale
      }
    }
  }
  category {
    id
    ...knowledgeBaseCategoryBreadcrumb
  }
  tags
  attachments {
    id
    internalId
    name
    size
    type
    preferences
  }
}
    `;