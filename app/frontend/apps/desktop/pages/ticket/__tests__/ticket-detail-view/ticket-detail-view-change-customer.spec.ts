// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'
import { waitFor, within } from '@testing-library/vue'
import { flushPromises } from '@vue/test-utils'

import FormUpdaterUser from '#tests/graphql/factories/types/FormUpdaterUser.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { mockFormUpdaterQuery } from '#shared/components/Form/graphql/queries/formUpdater.mocks.ts'
import { mockObjectManagerFrontendAttributesQuery } from '#shared/entities/core/attributes/graphql/queries/objectManagerFrontendAttributes.mocks.ts'
import { mockTicketQuery } from '#shared/entities/ticket/graphql/queries/ticket.mocks.ts'
import { createDummyTicket } from '#shared/entities/ticket-article/__tests__/mocks/ticket.ts'
import { mockUserAddMutation } from '#shared/entities/user/graphql/mutations/add.mocks.ts'
import { EnumFormUpdaterId, EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { mockLinkListQuery } from '#desktop/entities/link/graphql/queries/linkList.mocks.ts'

const openChangeCustomer = async () => {
  mockPermissions(['ticket.agent'])
  mockTicketQuery({ ticket: createDummyTicket() })
  mockLinkListQuery({ linkList: [] })

  mockObjectManagerFrontendAttributesQuery((variables) =>
    variables.object === EnumObjectManagerObjects.User
      ? {
          objectManagerFrontendAttributes: {
            attributes: [],
            screens: [{ name: 'create', attributes: ['firstname', 'lastname', 'email'] }],
          },
        }
      : {},
  )
  mockFormUpdaterQuery((variables) =>
    variables.formUpdaterId === EnumFormUpdaterId.FormUpdaterUpdaterUserCreate
      ? { formUpdater: FormUpdaterUser() }
      : {},
  )

  const view = await visitView('/tickets/1')

  const sidebar = view.getByLabelText('Content sidebar')

  await view.events.click(within(sidebar).getByRole('button', { name: 'Action menu button' }))
  await view.events.click(await view.findByRole('button', { name: 'Change customer' }))

  const changeCustomer = await view.findByRole('complementary', { name: 'Change customer' })

  return { view, changeCustomer }
}

const openCreateCustomer = async ({
  view,
  changeCustomer,
}: Awaited<ReturnType<typeof openChangeCustomer>>) => {
  await view.events.click(
    await within(changeCustomer).findByRole('link', { name: 'Create new customer' }),
  )

  const createCustomer = await view.findByRole('complementary', { name: 'Create new customer' })

  return createCustomer
}

describe('Ticket detail view change customer', () => {
  it('keeps the original change customer form mounted while creating a customer', async () => {
    const { view, changeCustomer: parent } = await openChangeCustomer()
    const field = await within(parent).findByLabelText('Customer')
    await waitFor(() => expect(field).toHaveFocus())
    const customer = getNode(field.id)
    expect(customer?.value).toBe(2)
    await customer?.input(null, false)
    await waitFor(() =>
      expect(within(parent).queryByLabelText('Organization')).not.toBeInTheDocument(),
    )
    const createCustomer = await openCreateCustomer({ view, changeCustomer: parent })

    expect(parent).toBeInTheDocument()
    expect(parent).not.toBeVisible()

    await view.events.click(
      await within(createCustomer).findByRole('button', { name: 'Cancel & go back' }),
    )

    const changeCustomer = await view.findByRole('complementary', { name: 'Change customer' })

    expect(changeCustomer).toBe(parent)
    expect(
      view.queryByRole('complementary', { name: 'Create new customer' }),
    ).not.toBeInTheDocument()
    expect(await within(changeCustomer).findByLabelText('Customer')).toBe(field)
    expect(getNode(field.id)).toBe(customer)
    expect(customer?.value).toBeNull()
    expect(within(changeCustomer).queryByLabelText('Organization')).not.toBeInTheDocument()
  })

  it('returns to "Change customer" with the created customer selected', async () => {
    mockUserAddMutation({
      userAdd: {
        user: {
          id: convertToGraphQLId('User', 42),
          internalId: 42,
          fullname: 'Nova Customer',
          hasSecondaryOrganizations: false,
        },
        errors: null,
      },
    })

    const { view, changeCustomer: parent } = await openChangeCustomer()
    const createCustomer = await openCreateCustomer({ view, changeCustomer: parent })

    // A submit before the form has settled and answered its form updater is dropped.
    await waitFor(() => expect(within(createCustomer).getByLabelText('First name')).toHaveFocus())
    await flushPromises()
    await flushPromises()

    await view.events.click(within(createCustomer).getByRole('button', { name: 'Create' }))

    const changeCustomer = await view.findByRole('complementary', { name: 'Change customer' })

    expect(await within(changeCustomer).findByLabelText('Nova Customer')).toBeInTheDocument()
  })
})
