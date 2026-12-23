import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './textModuleDelete.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockTextModuleDeleteMutation(defaults: Mocks.MockDefaultsValue<Types.TextModuleDeleteMutation, Types.TextModuleDeleteMutationVariables>) {
  return Mocks.mockGraphQLResult(Operations.TextModuleDeleteDocument, defaults)
}

export function waitForTextModuleDeleteMutationCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.TextModuleDeleteMutation>(Operations.TextModuleDeleteDocument)
}

export function mockTextModuleDeleteMutationError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.TextModuleDeleteDocument, message, extensions);
}
