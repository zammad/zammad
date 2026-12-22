// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { renderComponent } from '#tests/support/components/index.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { mockRouterHooks } from '#tests/support/mock-vue-router.ts'

import { EnumOrganizationSharingMode } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { TicketSidebarScreenType } from '../../../../types/sidebar.ts'
import organizationSidebarPlugin from '../../plugins/organization.ts'
import TicketSidebarOrganizationContent from '../TicketSidebarOrganizationContent.vue'

mockRouterHooks()

const sharingModeAttribute = {
  name: 'sharing_mode',
  display: 'Ticket sharing',
  dataType: 'select',
  dataOption: {
    options: { none: 'None', per_role: 'Per role', per_member: 'Per member', everyone: 'Everyone' },
    historical_options: {
      none: 'None',
      per_role: 'Per role',
      per_member: 'Per member',
      everyone: 'Everyone',
    },
    translate: true,
  },
  isInternal: true,
}

const renderTicketSidebarOrganizationContent = async ({ props, ...options }: any = {}) => {
  const result = renderComponent(TicketSidebarOrganizationContent, {
    props: {
      sidebarPlugin: organizationSidebarPlugin,
      organization: {
        name: 'Zammad Foundation',
        domain: 'zammad.org',
        active: true,
        policy: {
          update: true,
        },
      },
      modelValue: {},
      organizationMembers: {
        array: [
          {
            __typename: 'User',
            id: convertToGraphQLId('User', 2),
            internalId: 2,
            firstname: 'Nicole',
            lastname: 'Braun',
            fullname: 'Nicole Braun',
          },
        ],
        totalCount: 2,
      },
      entityAttributes: [
        {
          name: 'domain',
          display: 'Domain',
          dataType: 'input',
          dataOption: {
            type: 'text',
            maxlength: 150,
            null: true,
            item_class: 'formGroup--halfSize',
          },
          isInternal: true,
        },
      ],
      context: {
        screenType: TicketSidebarScreenType.TicketCreate,
      },
      ...props,
    },
    router: true,
    ...options,
  })

  return result
}

describe('TicketSidebarOrganizationContent.vue', () => {
  it('renders organization info', async () => {
    mockPermissions(['ticket.agent'])

    const wrapper = await renderTicketSidebarOrganizationContent()

    expect(wrapper.getByRole('heading', { level: 2 })).toHaveTextContent('Organization')

    expect(wrapper.getByRole('img', { name: 'Avatar (Zammad Foundation)' })).toBeInTheDocument()

    expect(wrapper.getByText('Zammad Foundation')).toBeInTheDocument()
    expect(wrapper.getByText('Domain')).toBeInTheDocument()
    expect(wrapper.getByText('zammad.org')).toBeInTheDocument()

    expect(wrapper.getByText('Members')).toBeInTheDocument()

    expect(
      await wrapper.findByRole('link', {
        name: 'Avatar (Nicole Braun) Nicole Braun',
      }),
    ).toHaveAttribute('href', '/users/2')

    expect(wrapper.getByRole('button', { name: 'Show more' })).toBeInTheDocument()
  })

  it('renders the sharing mode with the number of selected roles', async () => {
    mockPermissions(['ticket.agent', 'admin.organization'])

    const wrapper = await renderTicketSidebarOrganizationContent({
      props: {
        organization: {
          __typename: 'Organization',
          name: 'Zammad Foundation',
          active: true,
          policy: { update: true },
          sharingMode: EnumOrganizationSharingMode.PerRole,
          sharingRoles: { totalCount: 1 },
          sharingMembers: { totalCount: 0 },
        },
        entityAttributes: [sharingModeAttribute],
      },
    })

    expect(wrapper.getByText('Ticket sharing').parentElement).toHaveTextContent('Per role (1)')
  })

  it('renders no sharing mode without the attribute', async () => {
    mockPermissions(['ticket.agent'])

    const wrapper = await renderTicketSidebarOrganizationContent({
      props: {
        organization: {
          __typename: 'Organization',
          name: 'Zammad Foundation',
          domain: 'zammad.org',
          active: true,
          policy: { update: true },
          sharingMode: null,
          sharingRoles: null,
          sharingMembers: null,
        },
        entityAttributes: [sharingModeAttribute],
      },
    })

    expect(wrapper.getByText('Zammad Foundation')).toBeInTheDocument()
    expect(wrapper.queryByText('Ticket sharing')).not.toBeInTheDocument()
  })
})
