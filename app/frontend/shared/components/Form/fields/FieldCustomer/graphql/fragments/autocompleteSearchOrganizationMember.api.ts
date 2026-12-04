import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const AutocompleteSearchOrganizationMemberFragmentDoc = gql`
    fragment autocompleteSearchOrganizationMember on User {
  id
  internalId
  login
  image
  firstname
  lastname
  fullname
  email
  phone
  outOfOffice
  outOfOfficeStartAt
  outOfOfficeEndAt
  active
  vip
  hasSecondaryOrganizations
}
    `;