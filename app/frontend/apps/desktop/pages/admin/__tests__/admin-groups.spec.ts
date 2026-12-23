// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { within } from '@testing-library/vue'

import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { mockObjectManagerFrontendAttributesQuery } from '#shared/entities/core/attributes/graphql/queries/objectManagerFrontendAttributes.mocks.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { mockGroupListQuery } from '#desktop/pages/admin/graphql/queries/groupList.mocks.ts'

const introduction =
  'Groups sort tickets and decide which agents can see and work on them. Every ticket belongs to exactly one group.'

const group = (id: number, name: string, active = true) => ({
  node: {
    __typename: 'Group' as const,
    id: convertToGraphQLId('Group', id),
    name,
    nameLast: name.split('::').at(-1),
    active,
  },
  cursor: `cursor-${id}`,
})

const groupList = (edges: ReturnType<typeof group>[]) => ({
  groupList: {
    totalCount: edges.length,
    edges,
    pageInfo: { endCursor: null, hasNextPage: false },
  },
})

describe('admin groups page', () => {
  beforeEach(() => {
    mockPermissions(['admin.group'])

    mockObjectManagerFrontendAttributesQuery({
      objectManagerFrontendAttributes: {
        attributes: [
          {
            __typename: 'ObjectManagerFrontendAttribute',
            name: 'name',
            display: 'Name',
            dataType: 'input',
            dataOption: { type: 'text', null: false },
            isInternal: true,
            screens: {},
          },
        ],
        screens: [],
      },
    })
  })

  it('explains groups when there is none yet', async () => {
    mockGroupListQuery(groupList([]))

    const view = await visitView('/admin/groups')

    expect(await view.findByText('No groups yet')).toBeInTheDocument()
    expect(view.getByText(introduction)).toBeInTheDocument()
    expect(view.getByText('Create a group to get started.')).toBeInTheDocument()
  })

  describe('with groups', () => {
    beforeEach(() => {
      mockGroupListQuery(({ search }) =>
        groupList(search ? [] : [group(1, 'Sales::EMEA'), group(2, 'Sales2', false)]),
      )
    })

    it('labels an inactive group', async () => {
      const view = await visitView('/admin/groups')

      const row = (await view.findByText('Sales2')).closest('tr') as HTMLElement

      expect(within(row).getByText('Inactive')).toBeInTheDocument()
      expect(view.queryByText(introduction)).not.toBeInTheDocument()
    })

    it('explains groups in the description', async () => {
      const view = await visitView('/admin/groups')

      await view.events.click(await view.findByRole('button', { name: 'Description' }))

      const flyout = await view.findByRole('complementary', { name: 'Groups' })

      expect(within(flyout).getByText(introduction)).toBeInTheDocument()
    })

    it('says only that nothing matches a search', async () => {
      const view = await visitView('/admin/groups')

      await view.findByText('Sales2')

      await view.events.type(view.getByRole('searchbox', { name: 'Search groups…' }), 'nothing')

      expect(await view.findByText('No matching entries')).toBeInTheDocument()
      expect(view.getByText('Try a different search term.')).toBeInTheDocument()
      expect(view.queryByText(introduction)).not.toBeInTheDocument()
    })
  })
})
