import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import * as VueApolloComposable from '@vue/apollo-composable';

export const UserCurrentOtherSessionListDocument = gql`
    query userCurrentOtherSessionList {
  userCurrentOtherSessionList {
    lastActiveAt
    browser
    os
    location
  }
}
    `;
export function useUserCurrentOtherSessionListQuery(options: VueApolloComposable.useQuery.Options<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables> = {}) {
  return VueApolloComposable.useQuery<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables>(UserCurrentOtherSessionListDocument, options);
}
export function useUserCurrentOtherSessionListLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables>(UserCurrentOtherSessionListDocument, options);
}
export type UserCurrentOtherSessionListQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables>;