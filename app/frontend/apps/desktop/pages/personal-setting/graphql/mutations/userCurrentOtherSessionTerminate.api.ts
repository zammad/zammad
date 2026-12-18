import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const UserCurrentOtherSessionTerminateDocument = gql`
    mutation userCurrentOtherSessionTerminate {
  userCurrentOtherSessionTerminate {
    success
    errors {
      ...errors
    }
  }
}
    ${ErrorsFragmentDoc}`;
export function useUserCurrentOtherSessionTerminateMutation(options: VueApolloComposable.useMutation.Options<Types.UserCurrentOtherSessionTerminateMutation, Types.UserCurrentOtherSessionTerminateMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.UserCurrentOtherSessionTerminateMutation, Types.UserCurrentOtherSessionTerminateMutationVariables>(UserCurrentOtherSessionTerminateDocument, options);
}
export type UserCurrentOtherSessionTerminateMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.UserCurrentOtherSessionTerminateMutation, Types.UserCurrentOtherSessionTerminateMutationVariables>;