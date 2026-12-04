import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AutocompleteSearchOrganizationMemberFragmentDoc } from '../../fragments/autocompleteSearchOrganizationMember.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const AutocompleteSearchOrganizationMembersDocument = gql`
    query autocompleteSearchOrganizationMembers($organizationId: ID!, $first: Int!, $after: String) {
  organization(organizationId: $organizationId) {
    id
    allMembers(first: $first, after: $after) @connection(key: "autocompleteSearch") {
      edges {
        cursor
        node {
          __typename
          ...autocompleteSearchOrganizationMember
        }
      }
      pageInfo {
        endCursor
        hasNextPage
      }
    }
  }
}
    ${AutocompleteSearchOrganizationMemberFragmentDoc}`;
export function useAutocompleteSearchOrganizationMembersQuery(options: VueApolloComposable.useQuery.Options<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>) {
  return VueApolloComposable.useQuery<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>(AutocompleteSearchOrganizationMembersDocument, options);
}
export function useAutocompleteSearchOrganizationMembersLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>(AutocompleteSearchOrganizationMembersDocument, options);
}
export type AutocompleteSearchOrganizationMembersQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>;