import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const AdminGroupAttributesFragmentDoc = gql`
    fragment adminGroupAttributes on Group {
  id
  name
  nameLast
  parentId
  active
  note
  assignmentTimeout
  followUpPossible
  followUpAssignment
  reopenTimeInDays
  emailAddressId
  signatureId
  sharedDrafts
  summaryGeneration
  objectAttributeValues {
    ...objectAttributeValues
  }
  updatedAt
}
    `;