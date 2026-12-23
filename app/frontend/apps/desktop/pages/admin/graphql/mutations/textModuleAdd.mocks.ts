import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './textModuleAdd.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockTextModuleAddMutation(defaults: Mocks.MockDefaultsValue<Types.TextModuleAddMutation, Types.TextModuleAddMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.TextModuleAddDocument, defaults)
}

export function waitForTextModuleAddMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.TextModuleAddMutation>(Operations.TextModuleAddDocument)
}

export function mockTextModuleAddMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.TextModuleAddDocument, message, extensions);
}
