import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './groupList.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockGroupListQuery(defaults: Mocks.MockDefaultsValue<Types.GroupListQuery, Types.GroupListQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.GroupListDocument, defaults)
}

export function waitForGroupListQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.GroupListQuery>(Operations.GroupListDocument)
}

export function mockGroupListQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.GroupListDocument, message, extensions);
}
