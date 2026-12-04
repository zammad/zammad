// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type {
  AutocompleteSearchOrganizationMemberFragment,
  Organization,
} from '#shared/graphql/types.ts'

export type MemberOrganization = Pick<Organization, 'id' | 'internalId' | 'name' | 'active'>

export interface MemberConnection {
  edges: { cursor?: string; node: AutocompleteSearchOrganizationMemberFragment }[]
  pageInfo: { endCursor?: Maybe<string>; hasNextPage: boolean }
}
