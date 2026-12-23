import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './settings.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockSettingsQuery(defaults: Mocks.MockDefaultsValue<Types.SettingsQuery, Types.SettingsQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.SettingsDocument, defaults)
}

export function waitForSettingsQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.SettingsQuery>(Operations.SettingsDocument)
}

export function mockSettingsQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.SettingsDocument, message, extensions);
}
