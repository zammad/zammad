import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { OrganizationAttributesFragmentDoc } from '../fragments/organizationAttributes.api';
import { ObjectAttributeValuesFragmentDoc } from '../../../../graphql/fragments/objectAttributeValues.api';
import { OrganizationMembersWithFetchMoreFragmentDoc } from '../fragments/organizationMembersWithFetchMore.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const OrganizationUpdatesDocument = gql`
    subscription organizationUpdates($organizationId: ID!, $first: Int, $after: String, $initial: Boolean = false) {
  organizationUpdates(organizationId: $organizationId, initial: $initial) {
    organization {
      ...organizationAttributes
      ...organizationMembersWithFetchMore
      sharingRoles {
        totalCount
      }
      sharingMembers {
        totalCount
      }
      policy {
        update
      }
      ticketsCount {
        open
        closed
        openSearchQuery
        closedSearchQuery
      }
    }
  }
}
    ${OrganizationAttributesFragmentDoc}
${ObjectAttributeValuesFragmentDoc}
${OrganizationMembersWithFetchMoreFragmentDoc}`;
export function useOrganizationUpdatesSubscription(options: VueApolloComposable.useSubscription.Options<Types.OrganizationUpdatesSubscription, Types.OrganizationUpdatesSubscriptionVariables>) {
  return VueApolloComposable.useSubscription<Types.OrganizationUpdatesSubscription, Types.OrganizationUpdatesSubscriptionVariables>(OrganizationUpdatesDocument, options);
}
export type OrganizationUpdatesSubscriptionCompositionFunctionResult = VueApolloComposable.useSubscription.Result<Types.OrganizationUpdatesSubscription, Types.OrganizationUpdatesSubscriptionVariables>;