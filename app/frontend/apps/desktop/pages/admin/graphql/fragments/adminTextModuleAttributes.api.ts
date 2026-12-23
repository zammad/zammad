import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const AdminTextModuleAttributesFragmentDoc = gql`
    fragment adminTextModuleAttributes on TextModule {
  id
  name
  keywords
  content
  note
  active
  groupIds
  groupNames
  updatedAt
}
    `;