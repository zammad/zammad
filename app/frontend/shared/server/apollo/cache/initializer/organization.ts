// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { Kind } from 'graphql'

import registerNotNormalizedObjectFieldsMerge from '#shared/server/apollo/cache/utils/registerNotNormalizedObjectFieldsMerge.ts'

import registerRelayStylePagination from '../utils/registerRelayStylePagination.ts'

import type { InMemoryCacheConfig, KeyArgsFunction } from '@apollo/client/cache'

// A query which names its members with `@connection(key: …)` pages through a list of its own,
//   all others keep sharing the one of the organization.
const membersConnectionKeyArgs: KeyArgsFunction = (_args, { field }) => {
  const key = field?.directives
    ?.find((directive) => directive.name.value === 'connection')
    ?.arguments?.find((argument) => argument.name.value === 'key')?.value

  return key?.kind === Kind.STRING ? key.value : false
}

export default function register(config: InMemoryCacheConfig) {
  registerNotNormalizedObjectFieldsMerge(config, 'Organization', ['allMembers', 'ticketsCount'])

  // Different page size requests won't override the cache it will
  // receive whatever entries are already cached. However, fetching new data can
  // overwrite the cache, which may affect other components relying on that data.
  return registerRelayStylePagination(
    config,
    'allMembers',
    membersConnectionKeyArgs,
    'Organization',
  )
}
