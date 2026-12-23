import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './settingUpdate.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockSettingUpdateMutation(defaults: Mocks.MockDefaultsValue<Types.SettingUpdateMutation, Types.SettingUpdateMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.SettingUpdateDocument, defaults)
}

export function waitForSettingUpdateMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.SettingUpdateMutation>(Operations.SettingUpdateDocument)
}

export function mockSettingUpdateMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.SettingUpdateDocument, message, extensions);
}
