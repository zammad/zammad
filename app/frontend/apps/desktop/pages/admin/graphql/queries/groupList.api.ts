import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminGroupAttributesFragmentDoc } from '../fragments/adminGroupAttributes.api';
import { ObjectAttributeValuesFragmentDoc } from '../../../../../../shared/graphql/fragments/objectAttributeValues.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const GroupListDocument = gql`
    query groupList($search: String, $orderBy: String, $orderDirection: EnumOrderDirection, $cursor: String, $pageSize: Int = 30) {
  groupList(
    search: $search
    orderBy: $orderBy
    orderDirection: $orderDirection
    after: $cursor
    first: $pageSize
  ) {
    totalCount
    edges {
      node {
        ...adminGroupAttributes
      }
      cursor
    }
    pageInfo {
      endCursor
      hasNextPage
    }
  }
}
    ${AdminGroupAttributesFragmentDoc}
${ObjectAttributeValuesFragmentDoc}`;
export function useGroupListQuery(options: VueApolloComposable.useQuery.Options<Types.GroupListQuery, Types.GroupListQueryVariables> = {}) {
  return VueApolloComposable.useQuery<Types.GroupListQuery, Types.GroupListQueryVariables>(GroupListDocument, options);
}
export function useGroupListLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.GroupListQuery, Types.GroupListQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.GroupListQuery, Types.GroupListQueryVariables>(GroupListDocument, options);
}
export type GroupListQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.GroupListQuery, Types.GroupListQueryVariables>;