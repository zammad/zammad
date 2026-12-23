import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminSettingAttributesFragmentDoc } from '../fragments/adminSettingAttributes.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const SettingsDocument = gql`
    query settings($area: String) {
  settings(area: $area) {
    ...adminSettingAttributes
  }
}
    ${AdminSettingAttributesFragmentDoc}`;
export function useSettingsQuery(options: VueApolloComposable.useQuery.Options<Types.SettingsQuery, Types.SettingsQueryVariables> = {}) {
  return VueApolloComposable.useQuery<Types.SettingsQuery, Types.SettingsQueryVariables>(SettingsDocument, options);
}
export function useSettingsLazyQuery(options?: VueApolloComposable.useLazyQuery.Options<Types.SettingsQuery, Types.SettingsQueryVariables>) {
  return VueApolloComposable.useLazyQuery<Types.SettingsQuery, Types.SettingsQueryVariables>(SettingsDocument, options);
}
export type SettingsQueryCompositionFunctionResult = VueApolloComposable.useQuery.Result<Types.SettingsQuery, Types.SettingsQueryVariables>;