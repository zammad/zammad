import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './userCurrentOtherSessionTerminate.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockUserCurrentOtherSessionTerminateMutation(defaults: Mocks.MockDefaultsValue<Types.UserCurrentOtherSessionTerminateMutation, Types.UserCurrentOtherSessionTerminateMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.UserCurrentOtherSessionTerminateDocument, defaults)
}

export function waitForUserCurrentOtherSessionTerminateMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.UserCurrentOtherSessionTerminateMutation>(Operations.UserCurrentOtherSessionTerminateDocument)
}

export function mockUserCurrentOtherSessionTerminateMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.UserCurrentOtherSessionTerminateDocument, message, extensions);
}
