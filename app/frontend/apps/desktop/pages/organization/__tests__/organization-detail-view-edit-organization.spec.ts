// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor, within } from '@testing-library/vue'

import FormUpdaterOrganization from '#tests/graphql/factories/types/FormUpdaterOrganization.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import {
  mockAutocompleteSearchUserQuery,
  waitForAutocompleteSearchUserQueryCalls,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.mocks.ts'
import { mockFormUpdaterQuery } from '#shared/components/Form/graphql/queries/formUpdater.mocks.ts'
import { mockObjectManagerFrontendAttributesQuery } from '#shared/entities/core/attributes/graphql/queries/objectManagerFrontendAttributes.mocks.ts'
import { waitForOrganizationUpdateMutationCalls } from '#shared/entities/organization/graphql/mutations/update.mocks.ts'
import { mockOrganizationQuery } from '#shared/entities/organization/graphql/queries/organization.mocks.ts'
import { EnumOrganizationSharingMode, type Organization } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

const organization: Organization = {
  id: convertToGraphQLId('Organization', 1),
  internalId: 1,
  name: 'Zammad Foundation',
  sharingMode: EnumOrganizationSharingMode.Everyone,
  domain: '',
  domainAssignment: false,
  active: true,
  note: '<p dir="auto">note test</p><p dir="auto"></p>',
  vip: false,
  objectAttributeValues: [],
  createdAt: '2026-01-01T00:00:00Z',
  updatedAt: '2026-01-01T00:00:00Z',
  createdBy: null,
  updatedBy: null,
  __typename: 'Organization',
  allMembers: {
    edges: [],
    pageInfo: {
      endCursor: 'MQ',
      hasNextPage: false,
      hasPreviousPage: false,
      __typename: 'PageInfo',
    },
    totalCount: 0,
    __typename: 'UserConnection',
  },
  policy: {
    update: true,
    destroy: true,
    __typename: 'PolicyDefault',
  },
  ticketsCount: {
    open: 11,
    closed: 6,
    openSearchQuery: 'openSearchQuery',
    closedSearchQuery: 'closedSearchQuery',
    __typename: 'TicketCount',
  },
}

const editScreen = {
  objectManagerFrontendAttributes: {
    attributes: [],
    screens: [
      {
        name: 'edit',
        attributes: [
          'name',
          'sharing_mode',
          'domain_assignment',
          'domain',
          'note',
          'active',
          'test',
          'textarea',
        ],
      },
    ],
  },
}

const visitOrganizationView = async () => {
  const view = await visitView(`/organizations/${organization.internalId}`)

  const main = view.getByRole('main')
  const header = within(main).getByTestId('organization-detail-top-bar-full-details')

  return { view, main, header }
}

describe('Organization Detail View - Edit Organization', () => {
  beforeEach(() => {
    mockOrganizationQuery({ organization })
  })

  it('updates organization details', async () => {
    mockPermissions(['ticket.agent'])

    mockObjectManagerFrontendAttributesQuery(editScreen)

    mockFormUpdaterQuery({
      formUpdater: FormUpdaterOrganization(),
    })

    const { view, header } = await visitOrganizationView()

    await view.events.click(within(header).getByRole('button', { name: 'Additional actions' }))

    const popover = await view.findByRole('region', { name: 'Additional actions' })

    await view.events.click(within(popover).getByRole('button', { name: 'Edit' }))

    const flyout = await view.findByRole('complementary', { name: 'Edit organization' })

    const name = await within(flyout).findByLabelText('Name')

    await waitFor(() => expect(name).toBeVisible())

    await view.events.clear(name)
    await view.events.type(name, 'Updated organization name')

    const updateButton = within(flyout).getByRole('button', { name: 'Update' })

    await view.events.click(updateButton)

    const calls = await waitForOrganizationUpdateMutationCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({
      name: 'Updated organization name',
    })
  })
})

describe('Organization Detail View - Edit Organization - Ticket sharing', () => {
  const memberUser = {
    __typename: 'User' as const,
    id: convertToGraphQLId('User', 5),
    internalId: 5,
    firstname: 'Nicole',
    lastname: 'Braun',
    fullname: 'Nicole Braun',
    email: 'nicole.braun@example.com',
    image: null,
    vip: false,
    outOfOffice: false,
    active: true,
  }

  // As the backend sends it: the data of both pickers, Core Workflow shows the one of the mode.
  const sharingFields = (mode: 'per_role' | 'per_member' | 'none') => ({
    sharing_role_ids: {
      show: mode === 'per_role',
      initialValue: [3],
      options: [
        { value: 3, label: 'Customer team lead', memberCount: 2 },
        { value: 2, label: 'Customer', memberCount: 5 },
      ],
    },
    sharing_member_ids: {
      show: mode === 'per_member',
      initialValue: [5],
      options: [
        { value: 5, label: 'Nicole Braun', heading: 'Zammad Foundation', user: memberUser },
      ],
    },
  })

  const openEditFlyout = async (mode: 'per_role' | 'per_member' | 'none') => {
    mockPermissions(['ticket.agent', 'admin.organization'])
    mockObjectManagerFrontendAttributesQuery(editScreen)

    const formUpdater = FormUpdaterOrganization()

    mockFormUpdaterQuery({
      formUpdater: { ...formUpdater, fields: { ...formUpdater.fields, ...sharingFields(mode) } },
    })

    const { view, header } = await visitOrganizationView()

    await view.events.click(within(header).getByRole('button', { name: 'Additional actions' }))

    const popover = await view.findByRole('region', { name: 'Additional actions' })

    await view.events.click(within(popover).getByRole('button', { name: 'Edit' }))

    const flyout = await view.findByRole('complementary', { name: 'Edit organization' })

    await waitFor(() => expect(within(flyout).getByLabelText('Name')).toBeVisible())

    return { view, flyout }
  }

  beforeEach(() => {
    mockOrganizationQuery({ organization })
  })

  it('lists the selected roles with their member counts and saves the changed selection', async () => {
    const { view, flyout } = await openEditFlyout('per_role')

    const roles = within(flyout).getByRole('list', { name: 'Shared with roles Selected 1' })

    expect(within(roles).getByRole('listitem')).toHaveTextContent('Customer team lead (2)')
    expect(within(flyout).queryByText('Shared with members')).not.toBeInTheDocument()

    await view.events.click(within(flyout).getByRole('button', { name: 'Add role' }))

    const menu = await view.findByRole('menu')

    expect(within(menu).getByRole('option')).toHaveTextContent('Customer (5)')

    await view.events.click(within(menu).getByRole('option', { name: 'Customer (5)' }))
    await view.events.click(await within(menu).findByRole('button', { name: 'accept selection' }))

    const selectedRoles = await within(flyout).findByRole('list', {
      name: 'Shared with roles Selected 2',
    })

    const teamLead = within(selectedRoles)
      .getAllByRole('listitem')
      .find((row) => row.textContent?.includes('Customer team lead'))

    await view.events.click(within(teamLead!).getByRole('button', { name: 'Remove role' }))

    await view.events.click(within(flyout).getByRole('button', { name: 'Update' }))

    const calls = await waitForOrganizationUpdateMutationCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({
      sharingRoleIds: [convertToGraphQLId('Role', 2)],
    })
  })

  it('saves an emptied role selection', async () => {
    const { view, flyout } = await openEditFlyout('per_role')

    const roles = within(flyout).getByRole('list', { name: 'Shared with roles Selected 1' })

    await view.events.click(within(roles).getByRole('button', { name: 'Remove role' }))

    await view.events.click(within(flyout).getByRole('button', { name: 'Update' }))

    const calls = await waitForOrganizationUpdateMutationCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({ sharingRoleIds: [] })
  })

  it('lists the selected members and searches the members of the organization', async () => {
    const { view, flyout } = await openEditFlyout('per_member')

    const members = within(flyout).getByRole('list', { name: 'Shared with members Selected 1' })

    expect(within(members).getByRole('listitem')).toHaveTextContent('Nicole Braun')
    expect(within(members).getByRole('img', { name: 'Avatar (Nicole Braun)' })).toBeInTheDocument()
    expect(within(flyout).queryByText('Shared with roles')).not.toBeInTheDocument()

    mockAutocompleteSearchUserQuery({ autocompleteSearchUser: [] })

    await view.events.click(within(flyout).getByRole('button', { name: 'Add member' }))
    await view.events.debounced(() =>
      view.events.type(within(flyout).getByRole('searchbox', { name: 'Search…' }), 'nic'),
    )

    const calls = await waitForAutocompleteSearchUserQueryCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({
      query: 'nic',
      organizationId: organization.id,
    })
  })

  it('shows no picker when Core Workflow removes both', async () => {
    const { flyout } = await openEditFlyout('none')

    expect(within(flyout).queryByText('Shared with roles')).not.toBeInTheDocument()
    expect(within(flyout).queryByText('Shared with members')).not.toBeInTheDocument()
  })
})
