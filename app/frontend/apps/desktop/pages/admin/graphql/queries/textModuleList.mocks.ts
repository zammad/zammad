import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './textModuleList.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockTextModuleListQuery(defaults: Mocks.MockDefaultsValue<Types.TextModuleListQuery, Types.TextModuleListQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.TextModuleListDocument, defaults)
}

export function waitForTextModuleListQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.TextModuleListQuery>(Operations.TextModuleListDocument)
}

export function mockTextModuleListQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.TextModuleListDocument, message, extensions);
}
