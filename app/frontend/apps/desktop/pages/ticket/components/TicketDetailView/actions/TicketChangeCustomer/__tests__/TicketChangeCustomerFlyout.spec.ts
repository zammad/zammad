// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import '#tests/graphql/builders/mocks.ts'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import {
  mockAutocompleteSearchGenericQuery,
  waitForAutocompleteSearchGenericQueryCalls,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/generic.mocks.ts'
import { waitForTicketCustomerUpdateMutationCalls } from '#shared/entities/ticket/graphql/mutations/customerUpdate.mocks.ts'
import { createDummyTicket } from '#shared/entities/ticket-article/__tests__/mocks/ticket.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { testOptions } from '#desktop/components/Form/fields/FieldCustomer/__tests__/support/testOptions.ts'

import TicketChangeCustomerFlyout from '../TicketChangeCustomerFlyout.vue'

const renderChangeCustomerFlyout = () =>
  renderComponent(TicketChangeCustomerFlyout, {
    props: { ticket: createDummyTicket() },
    flyout: true,
    store: true,
    form: true,
    router: true,
  })

describe('TicketChangeCustomerFlyout', () => {
  it.each(['ticket.agent', 'admin.user'])(
    'offers to create a new customer with the %s permission',
    async (permission) => {
      mockPermissions([permission])

      const wrapper = renderChangeCustomerFlyout()

      expect(await wrapper.findByRole('link', { name: 'Create new customer' })).toBeInTheDocument()
    },
  )

  it('does not offer to create a new customer without a permission to create users', async () => {
    mockPermissions([])

    const wrapper = renderChangeCustomerFlyout()

    expect(await wrapper.findByLabelText('Customer')).toBeInTheDocument()
    expect(wrapper.queryByRole('link', { name: 'Create new customer' })).not.toBeInTheDocument()
  })

  it('updates customer information.', async () => {
    mockPermissions([])

    const wrapper = renderComponent(TicketChangeCustomerFlyout, {
      props: {
        ticket: createDummyTicket(),
      },
      flyout: true,
      store: true,
      form: true,
      router: true,
    })

    expect(wrapper.getByRole('heading', { name: 'Change customer', level: 2 })).toBeInTheDocument()

    expect(wrapper.getByIconName('user')).toBeInTheDocument()

    expect(await wrapper.findByLabelText('Customer')).toBeInTheDocument()

    expect(wrapper.getByLabelText('Nicole Braun')).toBeInTheDocument()

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: testOptions,
    })

    await wrapper.events.click(wrapper.getByLabelText('Customer'))

    expect(wrapper.getByRole('menu')).toBeInTheDocument()

    const filterElement = wrapper.getByRole('searchbox')

    await wrapper.events.type(filterElement, 'zammad')

    await waitForAutocompleteSearchGenericQueryCalls()

    await wrapper.events.click(wrapper.getAllByRole('option')[0])

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Update' }))

    const calls = await waitForTicketCustomerUpdateMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({
      input: {
        customerId: convertToGraphQLId('User', 2),
      },
      ticketId: convertToGraphQLId('Ticket', 1),
    })
  })
})
