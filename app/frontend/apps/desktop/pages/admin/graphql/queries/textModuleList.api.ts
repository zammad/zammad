import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminTextModuleAttributesFragmentDoc } from '../fragments/adminTextModuleAttributes.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const TextModuleListDocument = gql`
    query textModuleList($search: String, $orderBy: String, $orderDirection: EnumOrderDirection, $cursor: String, $pageSize: Int = 30) {
  textModuleList(
    search: $search
    orderBy: $orderBy
    orderDirection: $orderDirection
    after: $cursor
    first: $pageSize
  ) {
    totalCount
    edges {
      node {
        ...adminTextModuleAttributes
      }
      cursor
    }
    pageInfo {
      endCursor
      hasNextPage
    }
  }
}
    ${AdminTextModuleAttributesFragmentDoc}`;
export function useTextModuleListQuery(options: VueApolloComposable.useQuery.Options<Types.TextModuleListQuery, Types.TextModuleListQueryVariables> = {}) {
  return VueApolloComposable.useQuery<Types.TextModuleListQuery, Types.TextModuleListQueryVariables>(TextModuleListDocument, options);
}
export function useTextModuleListLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.TextModuleListQuery, Types.TextModuleListQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.TextModuleListQuery, Types.TextModuleListQueryVariables>(TextModuleListDocument, options);
}
export type TextModuleListQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.TextModuleListQuery, Types.TextModuleListQueryVariables>;