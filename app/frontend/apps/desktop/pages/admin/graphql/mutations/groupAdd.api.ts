import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminGroupAttributesFragmentDoc } from '../fragments/adminGroupAttributes.api';
import { ObjectAttributeValuesFragmentDoc } from '../../../../../../shared/graphql/fragments/objectAttributeValues.api';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const GroupAddDocument = gql`
    mutation groupAdd($input: GroupInput!) {
  groupAdd(input: $input) {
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
export function useGroupAddMutation(options: VueApolloComposable.useMutation.Options<Types.GroupAddMutation, Types.GroupAddMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.GroupAddMutation, Types.GroupAddMutationVariables>(GroupAddDocument, options);
}
export type GroupAddMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.GroupAddMutation, Types.GroupAddMutationVariables>;