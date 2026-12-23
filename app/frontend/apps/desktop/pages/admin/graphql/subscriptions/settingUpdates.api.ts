import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
import { AdminSettingAttributesFragmentDoc } from '../fragments/adminSettingAttributes.api';
import * as VueApolloComposable from '@vue/apollo-composable';

export const SettingUpdatesDocument = gql`
    subscription settingUpdates {
  settingUpdates {
    setting {
      ...adminSettingAttributes
    }
  }
}
    ${AdminSettingAttributesFragmentDoc}`;
export function useSettingUpdatesSubscription(options: VueApolloComposable.useSubscription.Options<Types.SettingUpdatesSubscription, Types.SettingUpdatesSubscriptionVariables> = {}) {
  return VueApolloComposable.useSubscription<Types.SettingUpdatesSubscription, Types.SettingUpdatesSubscriptionVariables>(SettingUpdatesDocument, options);
}
export type SettingUpdatesSubscriptionCompositionFunctionResult = VueApolloComposable.useSubscription.Result<Types.SettingUpdatesSubscription, Types.SettingUpdatesSubscriptionVariables>;