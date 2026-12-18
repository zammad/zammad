// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, expect, it } from 'vitest'

// The rule resolves the CJS build of graphql; building the schema from the
// ESM import would fail its cross-realm instanceOf checks.
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { buildSchema, parse, Source } = require('graphql')

// eslint-disable-next-line @typescript-eslint/no-require-imports
const { findMissingIdSelections } = require('../findMissingIdSelections.js')

const schema = buildSchema(`
  type Query {
    ticket: Ticket
    tickets: [Ticket!]!
    items: [Item!]!
    named: [Named!]!
    wide: [Wide!]!
  }

  interface Named {
    name: String
  }

  interface Tagged {
    tags: [String!]
  }

  type Ticket implements Named & Tagged {
    id: ID!
    name: String
    tags: [String!]
    owner: User
    state: TicketState
  }

  type User implements Named {
    id: ID!
    name: String
  }

  type TicketState {
    name: String
  }

  type Group implements Named {
    id: ID!
    name: String
  }

  union Item = Ticket | User

  union Wide = Ticket | User | Group
`)

const documentFile = (location: string, sdl: string, options = {}) => ({
  location,
  document: parse(new Source(sdl, location), options),
})

const find = (sdl: string | string[], allowedTypeNames: string[] = []) =>
  findMissingIdSelections({
    schema,
    documents: [sdl].flat().map((entry, index) => documentFile(`document${index}.graphql`, entry)),
    allowedTypeNames,
  })

describe('findMissingIdSelections', () => {
  describe('with the id selected', () => {
    it('accepts a directly selected id, also below a list field', () => {
      expect(find('query { ticket { id name } tickets { id name } }')).toEqual([])
    })

    it('accepts an id selected through an inline fragment', () => {
      expect(
        find('query { ticket { ... on Ticket { id } name } tickets { ... { id } name } }'),
      ).toEqual([])
    })

    it('accepts an id selected through a fragment of another document', () => {
      expect(
        find([
          'query { ticket { ...ticketAttributes } }',
          'fragment ticketAttributes on Ticket { id name }',
        ]),
      ).toEqual([])
    })

    it('accepts an id selected through a nested fragment spread', () => {
      expect(
        find([
          'query { ticket { ...ticketAttributes } }',
          'fragment ticketAttributes on Ticket { name ...ticketReference }',
          'fragment ticketReference on Ticket { id }',
        ]),
      ).toEqual([])
    })

    it('accepts an id selected through a fragment on an interface the type implements', () => {
      expect(
        find([
          'query { ticket { ...namedAttributes } }',
          'fragment namedAttributes on Named { name ... on Ticket { id } }',
        ]),
      ).toEqual([])
    })

    it('accepts a fragment without id when the place using it selects the id', () => {
      expect(
        find(['query { ticket { id ...ticketName } }', 'fragment ticketName on Ticket { name }']),
      ).toEqual([])
    })

    it('accepts union branches that each select the id', () => {
      expect(
        find([
          'query { items { ... on Ticket { id name } ...userAttributes } }',
          'fragment userAttributes on User { id name }',
        ]),
      ).toEqual([])
    })

    it('accepts a union branch without id next to a branch of the same type that selects it', () => {
      expect(
        find([
          'query { items { ... on Ticket { id } ...ticketName } }',
          'fragment ticketName on Ticket { name }',
        ]),
      ).toEqual([])
    })

    it('accepts a conditional spread next to an unconditional one of the same fragment', () => {
      expect(
        find([
          'query ($full: Boolean!) { ticket { ...ticketAttributes @include(if: $full) ...ticketAttributes } }',
          'fragment ticketAttributes on Ticket { id name }',
        ]),
      ).toEqual([])
    })

    it('accepts a union selection that only asks for the type name', () => {
      expect(find('query { items { __typename } }')).toEqual([])
    })

    it('accepts an object of a type without id', () => {
      expect(find('query { ticket { id state { name } } }')).toEqual([])
    })
  })

  describe('with the id missing', () => {
    it('reports the document, the line, the field and the type', () => {
      expect(find(['query { ticket { id } }', 'query {\n  ticket {\n    name\n  }\n}'])).toEqual([
        { location: 'document1.graphql', line: 2, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })

    it('reports a nested field where it is selected, also inside a fragment', () => {
      expect(
        find([
          'query { ticket { ...ticketAttributes } }',
          'fragment ticketAttributes on Ticket {\n  id\n  owner {\n    name\n  }\n}',
        ]),
      ).toEqual([{ location: 'document1.graphql', line: 3, fieldName: 'owner', typeName: 'User' }])
    })

    it('reports a fragment spread that does not select the id', () => {
      expect(
        find(['query { ticket { ...ticketName } }', 'fragment ticketName on Ticket { name }']),
      ).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })

    it('reports an aliased id', () => {
      expect(find('query { ticket { ticketId: id name } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })

    it('reports another field aliased as id', () => {
      expect(find('query { ticket { id: name } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })

    it('reports an id that a directive can drop', () => {
      expect(
        find([
          'query ($hide: Boolean!) { ticket { id @skip(if: $hide) name } }',
          'query ($full: Boolean!) { ticket { name ...ticketReference @include(if: $full) } }',
          'query ($full: Boolean!) { ticket { name ... @include(if: $full) { id } } }',
          'fragment ticketReference on Ticket { id }',
        ]),
      ).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
        { location: 'document1.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
        { location: 'document2.graphql', line: 1, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })

    it('reports the union branch that does not select the id at the line of the branch', () => {
      expect(
        find('query {\n  items {\n    ... on Ticket { id name }\n    ... on User { name }\n  }\n}'),
      ).toEqual([{ location: 'document0.graphql', line: 4, fieldName: 'items', typeName: 'User' }])
    })

    it('reports a union branch from another document in that document, with the field using it', () => {
      expect(
        find([
          'query { items { ... on Ticket { id name } ...userName } }',
          'fragment userName on User { name }',
        ]),
      ).toEqual([
        {
          location: 'document1.graphql',
          line: 1,
          fieldName: 'items',
          typeName: 'User',
          fieldLocation: 'document0.graphql',
          fieldLine: 1,
        },
      ])
    })

    it('reports only the types that can reach an interface branch inside a narrower branch', () => {
      expect(
        find('query { wide { ... on Tagged { ... on Named { name } } ... on User { id } } }'),
      ).toEqual([{ location: 'document0.graphql', line: 1, fieldName: 'wide', typeName: 'Ticket' }])
    })

    it.each([
      ['narrower spread first', '... on Tagged { ...namedName } ...namedName'],
      ['wider spread first', '...namedName ... on Tagged { ...namedName }'],
    ])(
      'reports every type a fragment reaches when it is also spread under a narrower branch (%s)',
      (_order, spreads) => {
        expect(
          find([
            `query { wide { ${spreads} ... on Ticket { id } } }`,
            'fragment namedName on Named { name }',
          ]),
        ).toEqual(
          ['User', 'Group'].map((typeName) => ({
            location: 'document1.graphql',
            line: 1,
            fieldName: 'wide',
            typeName,
            fieldLocation: 'document0.graphql',
            fieldLine: 1,
          })),
        )
      },
    )

    it('reports every type a union branch on an interface covers', () => {
      expect(find('query { items { ... on Named { name } } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'items', typeName: 'Ticket' },
        { location: 'document0.graphql', line: 1, fieldName: 'items', typeName: 'User' },
      ])
    })

    it('reports only the types without id for a union branch on an interface', () => {
      expect(find('query { items { ... on Ticket { id } ... on Named { name } } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'items', typeName: 'User' },
      ])
    })

    it('reports every type of an interface field that selects no id', () => {
      expect(find('query { named { name } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'named', typeName: 'Ticket' },
        { location: 'document0.graphql', line: 1, fieldName: 'named', typeName: 'User' },
        { location: 'document0.graphql', line: 1, fieldName: 'named', typeName: 'Group' },
      ])
    })

    it('reports the branch of an interface field that does not select the id', () => {
      expect(find('query { named { name ... on Ticket { id } ... on User { name } } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'named', typeName: 'User' },
        { location: 'document0.graphql', line: 1, fieldName: 'named', typeName: 'Group' },
      ])
    })

    it('reports every type only once per field', () => {
      expect(find('query { items { ... on User { name } ... on User { name } } }')).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'items', typeName: 'User' },
      ])
    })

    it('falls back to the location of the document for a field without source location', () => {
      expect(
        findMissingIdSelections({
          schema,
          documents: [
            documentFile('base.graphql', 'query { ticket { name } }', { noLocation: true }),
          ],
          allowedTypeNames: [],
        }),
      ).toEqual([
        { location: 'base.graphql', line: undefined, fieldName: 'ticket', typeName: 'Ticket' },
      ])
    })
  })

  describe('with an allow list', () => {
    it('accepts a type on the allow list without id', () => {
      expect(
        find('query { ticket { name } items { ... on Ticket { name } } }', ['Ticket']),
      ).toEqual([])
    })

    it('still reports the other types', () => {
      expect(find('query { ticket { name owner { name } } }', ['Ticket'])).toEqual([
        { location: 'document0.graphql', line: 1, fieldName: 'owner', typeName: 'User' },
      ])
    })
  })
})
