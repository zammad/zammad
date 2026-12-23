import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './textModuleUpdate.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockTextModuleUpdateMutation(defaults: Mocks.MockDefaultsValue<Types.TextModuleUpdateMutation, Types.TextModuleUpdateMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.TextModuleUpdateDocument, defaults)
}

export function waitForTextModuleUpdateMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.TextModuleUpdateMutation>(Operations.TextModuleUpdateDocument)
}

export function mockTextModuleUpdateMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.TextModuleUpdateDocument, message, extensions);
}
