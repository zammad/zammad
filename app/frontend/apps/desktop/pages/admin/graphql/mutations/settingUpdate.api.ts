import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { ErrorsFragmentDoc } from '../../../../../../shared/graphql/fragments/errors.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const SettingUpdateDocument = gql`
    mutation settingUpdate($name: String!, $value: JSON!) {
  settingUpdate(name: $name, value: $value) {
    setting {
      id
      value
    }
    errors {
      ...errors
    }
  }
}
    ${ErrorsFragmentDoc}`;
export function useSettingUpdateMutation(options: VueApolloComposable.useMutation.Options<Types.SettingUpdateMutation, Types.SettingUpdateMutationVariables> = {}) {
  return VueApolloComposable.useMutation<Types.SettingUpdateMutation, Types.SettingUpdateMutationVariables>(SettingUpdateDocument, options);
}
export type SettingUpdateMutationCompositionFunctionResult = VueApolloComposable.useMutation.Result<Types.SettingUpdateMutation, Types.SettingUpdateMutationVariables>;