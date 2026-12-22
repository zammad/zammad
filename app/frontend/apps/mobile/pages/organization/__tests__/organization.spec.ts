// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'

import { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockGraphQLApi, mockGraphQLSubscription } from '#tests/support/mock-graphql-api.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { setupView } from '#tests/support/mock-user.ts'
import { nullableMock, waitUntil } from '#tests/support/utils.ts'

import { AutocompleteSearchUserDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.api.ts'
import { FormUpdaterDocument } from '#shared/components/Form/graphql/queries/formUpdater.api.ts'
import { mockOnlineNotificationSeenGql } from '#shared/composables/__tests__/mocks/online-notification.ts'
import { OrganizationUpdateDocument } from '#shared/entities/organization/graphql/mutations/update.api.ts'
import { OrganizationDocument } from '#shared/entities/organization/graphql/queries/organization.api.ts'
import { OrganizationUpdatesDocument } from '#shared/entities/organization/graphql/subscriptions/organizationUpdates.api.ts'
import { EnumOrganizationSharingMode } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { i18n } from '#shared/i18n.ts'

import {
  defaultOrganization,
  mockOrganizationObjectAttributes,
} from '#mobile/entities/organization/__tests__/mocks/organization-mocks.ts'

const prepareMocks = () => {
  const organization = defaultOrganization()
  const mockApi = mockGraphQLApi(OrganizationDocument).willResolve({
    organization,
  })
  const mockSubscription = mockGraphQLSubscription(OrganizationUpdatesDocument)
  mockOrganizationObjectAttributes()

  return {
    organization,
    mockApi,
    mockSubscription,
  }
}

beforeEach(() => {
  mockOnlineNotificationSeenGql()
})

vi.hoisted(() => {
  vi.setSystemTime(new Date('2024-11-11T00:00:00Z'))
})

describe('static organization', () => {
  it('shows organization', async () => {
    mockPermissions(['admin.organization'])

    const { organization, mockApi, mockSubscription } = prepareMocks()

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(view.getByText(organization.name || 'Not Found')).toBeInTheDocument()

    expect(view.getByLabelText(`Avatar (${organization.name})`)).toBeAvatarElement({
      vip: !!organization.vip,
      active: !!organization.active,
      type: 'organization',
    })

    expect(view.getByRole('region', { name: 'Ticket sharing' })).toHaveTextContent('None')
    expect(view.getByRole('region', { name: 'Domain based assignment' })).toHaveTextContent('yes')

    expect(view.container).toHaveTextContent('Tickets')

    const openTickets = view.getByRole('link', { name: 'open 3' })
    const closedTickets = view.getByRole('link', { name: 'closed 1' })

    expect(openTickets).toHaveAttribute(
      'href',
      expect.stringContaining(`organization.id: ${organization.internalId}`),
    )
    expect(closedTickets).toHaveAttribute(
      'href',
      expect.stringContaining(`organization.id: ${organization.internalId}`),
    )

    await mockSubscription.next({
      data: {
        organizationUpdates: {
          __typename: 'OrganizationUpdatesPayload',
          organization: {
            ...organization,
            name: 'Updated Organization',
          },
        },
      },
    })

    expect(view.getByText('Updated Organization')).toBeInTheDocument()
  })

  it.each([
    [EnumOrganizationSharingMode.PerRole, 'Per role (2)'],
    [EnumOrganizationSharingMode.PerMember, 'Per member (0)'],
  ])(
    'shows the sharing mode %s with the number of selected roles or members',
    async (sharingMode, text) => {
      mockPermissions(['admin.organization'])

      const { organization, mockApi } = prepareMocks()

      mockApi.willResolve({
        organization: {
          ...organization,
          sharingMode,
          sharingRoles: { __typename: 'OrganizationSharingRoleConnection', totalCount: 2 },
        },
      })

      const view = await visitView(`/organizations/${organization.internalId}`)

      await waitUntil(() => mockApi.calls.resolve)

      expect(view.getByRole('region', { name: 'Ticket sharing' })).toHaveTextContent(text)
    },
  )

  it.each([
    [EnumOrganizationSharingMode.None, 'None'],
    [EnumOrganizationSharingMode.Everyone, 'Everyone'],
  ])('shows the sharing mode %s without a number', async (sharingMode, text) => {
    mockPermissions(['admin.organization'])

    const { organization, mockApi } = prepareMocks()

    mockApi.willResolve({ organization: { ...organization, sharingMode } })

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    const row = view.getByRole('region', { name: 'Ticket sharing' })

    expect(row).toHaveTextContent(text)
    expect(row).not.toHaveTextContent('(')
  })

  it('updates the number of selected members when the organization changes', async () => {
    mockPermissions(['admin.organization'])

    const { organization, mockApi, mockSubscription } = prepareMocks()
    const sharingOrganization = {
      ...organization,
      sharingMode: EnumOrganizationSharingMode.PerMember,
      sharingMembers: { __typename: 'UserConnection' as const, totalCount: 1 },
    }

    mockApi.willResolve({ organization: sharingOrganization })

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(view.getByRole('region', { name: 'Ticket sharing' })).toHaveTextContent('Per member (1)')

    await mockSubscription.next({
      data: {
        organizationUpdates: {
          __typename: 'OrganizationUpdatesPayload',
          organization: {
            ...sharingOrganization,
            sharingMembers: { __typename: 'UserConnection', totalCount: 2 },
          },
        },
      },
    })

    expect(view.getByRole('region', { name: 'Ticket sharing' })).toHaveTextContent('Per member (2)')
  })

  it('shows no sharing mode without the attribute', async () => {
    mockPermissions(['ticket.agent'])

    const { organization, mockApi } = prepareMocks()

    mockApi.willResolve({
      organization: {
        ...organization,
        sharingMode: null,
        sharingRoles: null,
        sharingMembers: null,
      },
    })

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(view.getByRole('region', { name: 'Domain based assignment' })).toBeInTheDocument()
    expect(view.queryByRole('region', { name: 'Ticket sharing' })).not.toBeInTheDocument()
  })

  it('shows organization members', async () => {
    mockPermissions(['admin.organization'])

    const organization = defaultOrganization()
    organization.vip = true
    const mockApi = mockGraphQLApi(OrganizationDocument).willResolve({
      organization: {
        ...organization,
        allMembers: {
          ...organization.allMembers,
          totalCount: 3,
          pageInfo: {
            endCursor: 'Mw',
          },
        },
      },
    })
    mockGraphQLSubscription(OrganizationUpdatesDocument)
    mockOrganizationObjectAttributes()

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(
      view.getByLabelText(`Avatar (${organization.name})`),
      'renders vip status correctly',
    ).toBeAvatarElement({
      vip: true,
      type: 'organization',
    })

    expect(view.container).toHaveTextContent('Members')

    const members = organization.allMembers?.edges || []

    expect(members).toHaveLength(1)
    expect(view.container).toHaveTextContent(members[0].node.fullname!)

    const image = Buffer.from('jane.png').toString('base64')
    mockApi.spies.resolve.mockResolvedValue({
      data: {
        organization: {
          ...organization,
          allMembers: {
            ...organization.allMembers,
            edges: nullableMock([
              {
                __typename: 'UserEdge',
                node: {
                  __typename: 'User',
                  id: convertToGraphQLId('User', 300),
                  internalId: 300,
                  vip: true,
                  outOfOffice: false,
                  outOfOfficeStartAt: null,
                  outOfOfficeEndAt: null,
                  firstname: 'Jane',
                  lastname: 'Hunter',
                  fullname: 'Jane Hunter',
                  image,
                  active: false,
                },
              },
              {
                __typename: 'UserEdge',
                node: {
                  __typename: 'User',
                  id: convertToGraphQLId('User', 400),
                  internalId: 400,
                  vip: true,
                  outOfOffice: true,
                  outOfOfficeStartAt: '2024-11-10',
                  outOfOfficeEndAt: '2024-11-20',
                  firstname: 'Max',
                  lastname: 'Mustermann',
                  fullname: 'Max Mustermann',
                  active: true,
                  image: null,
                },
              },
            ]),
            totalCount: 3,
            pageInfo: {
              endCursor: 'Mw',
            },
          },
        },
      },
    })

    await view.events.click(view.getByRole('button', { name: 'Show 2 more' }))
    await waitUntil(() => mockApi.calls.resolve > 1)

    const [, JD, JH, MM] = view.getAllByTestId('common-avatar')

    expect(JD).toBeAvatarElement({
      active: true,
      type: 'user',
    })

    expect(JH).toBeAvatarElement({
      active: false,
      image,
      vip: true,
      type: 'user',
    })

    expect(MM).toBeAvatarElement({
      vip: true,
      outOfOffice: true,
      type: 'user',
    })

    expect(view.container).toHaveTextContent(members[0].node.fullname!)
    expect(view.container).toHaveTextContent('Jane Hunter')
  })

  it('can edit organization with required update policy', async () => {
    const organization = defaultOrganization()
    const mockApi = mockGraphQLApi(OrganizationDocument).willResolve({
      organization,
    })
    mockGraphQLSubscription(OrganizationUpdatesDocument)
    mockOrganizationObjectAttributes()

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(view.getByRole('button', { name: 'Edit' })).toBeInTheDocument()
  })

  it('cannot edit organization without required update policy', async () => {
    const organization = defaultOrganization()
    organization.policy.update = false

    const mockApi = mockGraphQLApi(OrganizationDocument).willResolve({
      organization,
    })
    mockGraphQLSubscription(OrganizationUpdatesDocument)
    mockOrganizationObjectAttributes()

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    expect(view.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
  })

  it('redirects to error page if organization is not found', async () => {
    mockPermissions(['admin.organization'])

    const mockApi = mockGraphQLApi(OrganizationDocument).willFailWithNotFoundError()

    mockGraphQLSubscription(OrganizationUpdatesDocument)

    mockOrganizationObjectAttributes()

    const view = await visitView('/organizations/123')

    await waitUntil(() => mockApi.calls.error)

    await expect(view.findByText('Not found')).resolves.toBeInTheDocument()
  })

  it('redirects to error page if access to organization is forbidden', async () => {
    mockPermissions(['admin.organization'])

    const mockApi = mockGraphQLApi(OrganizationDocument).willFailWithForbiddenError()
    mockGraphQLSubscription(OrganizationUpdatesDocument)
    mockOrganizationObjectAttributes()

    const view = await visitView('/organizations/123')

    await waitUntil(() => mockApi.calls.error)

    await expect(view.findByText('Forbidden')).resolves.toBeInTheDocument()
  })
})

describe('editing the ticket sharing of an organization', () => {
  const roleOptions = [
    { value: 3, label: 'Customer team lead', memberCount: 2 },
    { value: 2, label: 'Customer', memberCount: 5 },
  ]

  const memberOptions = [
    {
      value: 5,
      label: 'Nicole Braun',
      heading: 'Some Organization',
      user: { __typename: 'User', id: convertToGraphQLId('User', 5), internalId: 5 },
    },
  ]

  // As the backend sends it: the data of both pickers, Core Workflow shows the one of the mode.
  const sharingFields = (mode: 'per_role' | 'per_member') => ({
    sharing_role_ids: {
      show: mode === 'per_role',
      initialValue: [3],
      options: roleOptions,
    },
    sharing_member_ids: {
      show: mode === 'per_member',
      initialValue: [5],
      options: memberOptions,
    },
  })

  const openEditDialog = async (fields: Record<string, unknown>) => {
    mockPermissions(['ticket.agent', 'admin.organization'])

    const { organization, mockApi } = prepareMocks()

    mockGraphQLApi(FormUpdaterDocument).willResolve({ formUpdater: { fields } })

    const mockUpdate = mockGraphQLApi(OrganizationUpdateDocument).willResolve({
      organizationUpdate: { organization, errors: null },
    })

    const view = await visitView(`/organizations/${organization.internalId}`)

    await waitUntil(() => mockApi.calls.resolve)

    await view.events.click(view.getByRole('button', { name: 'Edit' }))

    await getNode('organization-edit')?.settled

    return { view, organization, mockUpdate }
  }

  it('offers the roles with their member counts and saves the selection', async () => {
    const { view, organization, mockUpdate } = await openEditDialog(sharingFields('per_role'))

    expect(await view.findByLabelText('Shared with roles')).toBeInTheDocument()
    expect(view.queryByLabelText('Shared with members')).not.toBeInTheDocument()

    expect(view.getByLabelText('Shared with roles')).toHaveTextContent('Customer team lead (2)')

    await view.events.click(view.getByLabelText('Shared with roles'))

    const options = view.getAllByRole('option')

    expect(options.map((option) => option.textContent?.trim())).toEqual([
      'Customer (5)',
      'Customer team lead (2)',
    ])

    await view.events.click(options[0])
    await view.events.click(view.getByTestId('dialog-overlay'))

    await getNode('organization-edit')?.settled

    await view.events.click(view.getByRole('button', { name: 'Save' }))

    await waitUntil(() => mockUpdate.calls.resolve)

    expect(mockUpdate.spies.resolve).toHaveBeenCalledWith(
      expect.objectContaining({
        id: organization.id,
        input: expect.objectContaining({
          sharingRoleIds: [convertToGraphQLId('Role', 2), convertToGraphQLId('Role', 3)],
        }),
      }),
    )
  })

  it('shows the selected members and searches the members of the organization', async () => {
    const { view, organization } = await openEditDialog(sharingFields('per_member'))

    const mockSearch = mockGraphQLApi(AutocompleteSearchUserDocument).willResolve({
      autocompleteSearchUser: [],
    })

    expect(await view.findByLabelText('Shared with members')).toBeInTheDocument()
    expect(view.queryByLabelText('Shared with roles')).not.toBeInTheDocument()

    expect(view.getByLabelText('Shared with members')).toHaveTextContent('Nicole Braun')

    await view.events.click(view.getByLabelText('Shared with members'))

    const searchbox = await view.findByRole('searchbox')

    await view.events.debounced(() => view.events.type(searchbox, 'nic'))

    await waitUntil(() => mockSearch.calls.resolve)

    expect(mockSearch.spies.resolve).toHaveBeenCalledWith({
      input: expect.objectContaining({ query: 'nic', organizationId: organization.id }),
    })
  })

  it('shows the names of the selected members untranslated', async () => {
    i18n.setTranslationMap(new Map([['Nicole Braun', 'Translated Name']]))
    onTestFinished(() => i18n.setTranslationMap(new Map()))

    const { view } = await openEditDialog(sharingFields('per_member'))

    expect(await view.findByLabelText('Shared with members')).toHaveTextContent('Nicole Braun')
    expect(view.getByLabelText('Shared with members')).not.toHaveTextContent('Translated Name')
  })

  it('shows no picker when Core Workflow removes both', async () => {
    const { view } = await openEditDialog({
      sharing_role_ids: { show: false },
      sharing_member_ids: { show: false },
    })

    expect(await view.findByLabelText('Name')).toBeInTheDocument()

    expect(view.queryByLabelText('Shared with roles')).not.toBeInTheDocument()
    expect(view.queryByLabelText('Shared with members')).not.toBeInTheDocument()
  })
})

test('correctly redirects from organization hash-based routes', async () => {
  setupView('agent')
  prepareMocks()
  await visitView('/#organization/profile/1')
  const router = getTestRouter()
  const route = router.currentRoute.value
  expect(route.name).toBe('OrganizationDetailView')
  expect(route.params).toEqual({ internalId: '1' })
})
