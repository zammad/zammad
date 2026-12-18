import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './userCurrentAccessTokenExists.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockUserCurrentAccessTokenExistsQuery(defaults: Mocks.MockDefaultsValue<Types.UserCurrentAccessTokenExistsQuery, Types.UserCurrentAccessTokenExistsQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.UserCurrentAccessTokenExistsDocument, defaults)
}

export function waitForUserCurrentAccessTokenExistsQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.UserCurrentAccessTokenExistsQuery>(Operations.UserCurrentAccessTokenExistsDocument)
}

export function mockUserCurrentAccessTokenExistsQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.UserCurrentAccessTokenExistsDocument, message, extensions);
}
