// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { InMemoryCache } from '@apollo/client/cache'
import gql from 'graphql-tag'

import register from '../organization.ts'

const organizationId = 'gid://zammad/Organization/1'

const membersQuery = (directive = '') => gql`
  query members($organizationId: ID!, $first: Int!, $after: String) {
    organization(organizationId: $organizationId) {
      __typename
      id
      allMembers(first: $first, after: $after) ${directive} {
        __typename
        edges {
          __typename
          cursor
          node {
            __typename
            id
          }
        }
        pageInfo {
          __typename
          endCursor
          hasNextPage
        }
      }
    }
  }
`

const detailQuery = membersQuery()
const autocompleteQuery = membersQuery('@connection(key: "autocompleteSearch")')

const membersPage = (ids: number[], endCursor: string, hasNextPage = false) => ({
  organization: {
    __typename: 'Organization',
    id: organizationId,
    allMembers: {
      __typename: 'UserConnection',
      edges: ids.map((id) => ({
        __typename: 'UserEdge',
        cursor: `cursor-${id}`,
        node: { __typename: 'User', id: `gid://zammad/User/${id}` },
      })),
      pageInfo: { __typename: 'PageInfo', endCursor, hasNextPage },
    },
  },
})

const memberIds = (cache: InMemoryCache, query: typeof detailQuery) =>
  cache
    .readQuery<ReturnType<typeof membersPage>>({
      query,
      variables: { organizationId, first: 25 },
    })
    ?.organization.allMembers.edges.map((edge) => edge.node.id)

describe('organization cache initializer', () => {
  it('pages through the members of a query with a connection key in an entry of its own', () => {
    const cache = new InMemoryCache(register({}))

    cache.writeQuery({
      query: detailQuery,
      variables: { organizationId, first: 25 },
      data: membersPage([1], 'detail-end'),
    })

    cache.writeQuery({
      query: autocompleteQuery,
      variables: { organizationId, first: 25 },
      data: membersPage([2], 'cursor-2', true),
    })

    cache.writeQuery({
      query: autocompleteQuery,
      variables: { organizationId, first: 25, after: 'cursor-2' },
      data: membersPage([3], 'cursor-3'),
    })

    expect(memberIds(cache, detailQuery)).toEqual(['gid://zammad/User/1'])
    expect(memberIds(cache, autocompleteQuery)).toEqual([
      'gid://zammad/User/2',
      'gid://zammad/User/3',
    ])

    const organizationEntry = cache.extract()[`Organization:${organizationId}`]

    expect(Object.keys(organizationEntry ?? {})).toEqual(
      expect.arrayContaining(['allMembers', 'allMembers:autocompleteSearch']),
    )
  })

  it('replaces the members of the own entry when they are loaded again without a cursor', () => {
    const cache = new InMemoryCache(register({}))

    cache.writeQuery({
      query: autocompleteQuery,
      variables: { organizationId, first: 25 },
      data: membersPage([2], 'cursor-2', true),
    })

    cache.writeQuery({
      query: autocompleteQuery,
      variables: { organizationId, first: 25, after: 'cursor-2' },
      data: membersPage([3], 'cursor-3'),
    })

    cache.writeQuery({
      query: autocompleteQuery,
      variables: { organizationId, first: 25 },
      data: membersPage([2, 4], 'cursor-4'),
    })

    expect(memberIds(cache, autocompleteQuery)).toEqual([
      'gid://zammad/User/2',
      'gid://zammad/User/4',
    ])
  })
})
