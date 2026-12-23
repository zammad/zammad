import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminTextModuleAttributesFragmentDoc } from '../fragments/adminTextModuleAttributes.api';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const TextModuleUpdateDocument = gql`
    mutation textModuleUpdate($id: ID!, $input: TextModuleInput!) {
  textModuleUpdate(id: $id, input: $input) {
    textModule {
      ...adminTextModuleAttributes
    }
    errors {
      ...errors
    }
  }
}
    ${AdminTextModuleAttributesFragmentDoc}
${ErrorsFragmentDoc}`;
export function useTextModuleUpdateMutation(options: VueApolloComposable.useMutation.Options<Types.TextModuleUpdateMutation, Types.TextModuleUpdateMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.TextModuleUpdateMutation, Types.TextModuleUpdateMutationVariables>(TextModuleUpdateDocument, options);
}
export type TextModuleUpdateMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.TextModuleUpdateMutation, Types.TextModuleUpdateMutationVariables>;