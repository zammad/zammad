import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminTextModuleAttributesFragmentDoc } from '../fragments/adminTextModuleAttributes.api';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const TextModuleAddDocument = gql`
    mutation textModuleAdd($input: TextModuleInput!) {
  textModuleAdd(input: $input) {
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
export function useTextModuleAddMutation(options: VueApolloComposable.useMutation.Options<Types.TextModuleAddMutation, Types.TextModuleAddMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.TextModuleAddMutation, Types.TextModuleAddMutationVariables>(TextModuleAddDocument, options);
}
export type TextModuleAddMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.TextModuleAddMutation, Types.TextModuleAddMutationVariables>;