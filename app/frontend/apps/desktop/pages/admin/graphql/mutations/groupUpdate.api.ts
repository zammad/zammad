import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminGroupAttributesFragmentDoc } from '../fragments/adminGroupAttributes.api';
import { ObjectAttributeValuesFragmentDoc } from '../../../../../../shared/graphql/fragments/objectAttributeValues.api';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const GroupUpdateDocument = gql`
    mutation groupUpdate($id: ID!, $input: GroupInput!) {
  groupUpdate(id: $id, input: $input) {
    group {
      ...adminGroupAttributes
    }
    errors {
      ...errors
    }
  }
}
    ${AdminGroupAttributesFragmentDoc}
${ObjectAttributeValuesFragmentDoc}
${ErrorsFragmentDoc}`;
export function useGroupUpdateMutation(options: VueApolloComposable.useMutation.Options<Types.GroupUpdateMutation, Types.GroupUpdateMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.GroupUpdateMutation, Types.GroupUpdateMutationVariables>(GroupUpdateDocument, options);
}
export type GroupUpdateMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.GroupUpdateMutation, Types.GroupUpdateMutationVariables>;