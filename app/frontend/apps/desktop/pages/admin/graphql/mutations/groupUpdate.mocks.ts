import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './groupUpdate.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockGroupUpdateMutation(defaults: Mocks.MockDefaultsValue<Types.GroupUpdateMutation, Types.GroupUpdateMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.GroupUpdateDocument, defaults)
}

export function waitForGroupUpdateMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.GroupUpdateMutation>(Operations.GroupUpdateDocument)
}

export function mockGroupUpdateMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.GroupUpdateDocument, message, extensions);
}
