import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './userCurrentOtherSessionList.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockUserCurrentOtherSessionListQuery(defaults: Mocks.MockDefaultsValue<Types.UserCurrentOtherSessionListQuery, Types.UserCurrentOtherSessionListQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.UserCurrentOtherSessionListDocument, defaults)
}

export function waitForUserCurrentOtherSessionListQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.UserCurrentOtherSessionListQuery>(Operations.UserCurrentOtherSessionListDocument)
}

export function mockUserCurrentOtherSessionListQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.UserCurrentOtherSessionListDocument, message, extensions);
}
