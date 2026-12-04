import * as Types from '#shared/graphql/types.ts';

import * as Mocks from '#tests/graphql/builders/mocks.ts'
import * as Operations from './organizationMembers.api.ts'
import * as ErrorTypes from '#shared/types/error.ts'

export function mockAutocompleteSearchOrganizationMembersQuery(defaults: Mocks.MockDefaultsValue<Types.AutocompleteSearchOrganizationMembersQuery, Types.AutocompleteSearchOrganizationMembersQueryVariables>) {
  return Mocks.mockGraphQLResult(Operations.AutocompleteSearchOrganizationMembersDocument, defaults)
}

export function waitForAutocompleteSearchOrganizationMembersQueryCalls() {
  return Mocks.waitForGraphQLMockCalls<Types.AutocompleteSearchOrganizationMembersQuery>(Operations.AutocompleteSearchOrganizationMembersDocument)
}

export function mockAutocompleteSearchOrganizationMembersQueryError(message: string, extensions: {type: ErrorTypes.GraphQLErrorTypes }) {
  return Mocks.mockGraphQLResultWithError(Operations.AutocompleteSearchOrganizationMembersDocument, message, extensions);
}
