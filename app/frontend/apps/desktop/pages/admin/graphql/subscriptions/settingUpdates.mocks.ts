import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './settingUpdates.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function getSettingUpdatesSubscriptionHandler() {
  return Mocks.getGraphQLSubscriptionHandler<Types.SettingUpdatesSubscription>(Operations.SettingUpdatesDocument)
}
