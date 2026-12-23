import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const TextModuleDeleteDocument = gql`
    mutation textModuleDelete($id: ID!) {
  textModuleDelete(id: $id) {
    success
    errors {
      ...errors
    }
  }
}
    ${ErrorsFragmentDoc}`;
export function useTextModuleDeleteMutation(options: VueApolloComposable.useMutation.Options<Types.TextModuleDeleteMutation, Types.TextModuleDeleteMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.TextModuleDeleteMutation, Types.TextModuleDeleteMutationVariables>(TextModuleDeleteDocument, options);
}
export type TextModuleDeleteMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.TextModuleDeleteMutation, Types.TextModuleDeleteMutationVariables>;