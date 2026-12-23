import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './groupAdd.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockGroupAddMutation(defaults: Mocks.MockDefaultsValue<Types.GroupAddMutation, Types.GroupAddMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.GroupAddDocument, defaults)
}

export function waitForGroupAddMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.GroupAddMutation>(Operations.GroupAddDocument)
}

export function mockGroupAddMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.GroupAddDocument, message, extensions);
}
