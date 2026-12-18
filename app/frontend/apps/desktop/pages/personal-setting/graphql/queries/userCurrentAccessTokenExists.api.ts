import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import * as VueApolloComposable from '@vue/apollo-composable';

export const UserCurrentAccessTokenExistsDocument = gql`
    query userCurrentAccessTokenExists {
  userCurrentAccessTokenExists
}
    `;
export function useUserCurrentAccessTokenExistsQuery(options: VueApolloComposable.useQuery.Options<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables> = {}) {
  return VueApolloComposable.useQuery<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables>(UserCurrentAccessTokenExistsDocument, options);
}
export function useUserCurrentAccessTokenExistsLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables>(UserCurrentAccessTokenExistsDocument, options);
}
export type UserCurrentAccessTokenExistsQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables>;