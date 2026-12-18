import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const TicketArticleAttributesFragmentDoc = gql`
    fragment ticketArticleAttributes on TicketArticle {
  id
  internalId
  from {
    raw
    parsed {
      name
      emailAddress
      isSystemAddress
    }
  }
  messageId
  to {
    raw
    parsed {
      name
      emailAddress
      isSystemAddress
    }
  }
  cc {
    raw
    parsed {
      name
      emailAddress
      isSystemAddress
    }
  }
  subject
  replyTo {
    raw
    parsed {
      name
      emailAddress
      isSystemAddress
    }
  }
  messageId
  messageIdMd5
  inReplyTo
  contentType
  attachmentsWithoutInline {
    id
    internalId
    name
    size
    type
    preferences
  }
  preferences
  bodyWithUrls
  bodyRenderingError
  internal
  createdAt
  author {
    id
    fullname
    firstname
    lastname
    email
    active
    image
    vip
    outOfOffice
    outOfOfficeStartAt
    outOfOfficeEndAt
    authorizations {
      id
      provider
      uid
      username
    }
  }
  type {
    id
    name
    communication
  }
  sender {
    id
    name
  }
  securityState {
    encryptionMessage
    encryptionSuccess
    signingMessage
    signingSuccess
    type
  }
  mediaErrorState {
    error
  }
  detectedLanguage
  timeUnit
  accountedTimeType {
    id
    name
  }
  highlightedTexts {
    startIndex
    endIndex
    colorClass
  }
}
    `;