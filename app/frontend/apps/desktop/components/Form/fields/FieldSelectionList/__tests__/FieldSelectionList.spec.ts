// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode, reset } from '@formkit/core'
import { FormKit } from '@formkit/vue'
import { waitFor, within } from '@testing-library/vue'

import { getGraphQLMockCalls } from '#tests/graphql/builders/mocks.ts'
import { renderComponent } from '#tests/support/components/index.ts'
import { nullableMock, waitForNextTick } from '#tests/support/utils.ts'

import { AutocompleteSearchUserDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.api.ts'
import {
  mockAutocompleteSearchUserQuery,
  waitForAutocompleteSearchUserQueryCalls,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.mocks.ts'
import type { AutocompleteSearchUserEntry } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { i18n } from '#shared/i18n.ts'

import type { SelectionListOption } from '../types.ts'

const options: SelectionListOption[] = [
  { value: 1, label: 'Customer', secondaryLabel: '(12)' },
  { value: 2, label: 'Customer team lead', secondaryLabel: '(2)' },
  { value: 3, label: 'Brandt Facility – Team Leads', shortcut: 'BFT' },
  { value: 4, label: 'Logistics dispatch' },
]

const renderSelectionList = async (props: Record<string, unknown> = {}) => {
  const view = renderComponent(FormKit, {
    form: true,
    router: true,
    store: true,
    props: {
      id: 'selectionList',
      type: 'selectionList',
      name: 'selectionList',
      label: 'Roles',
      emptyLabel: 'No roles added yet.',
      addLabel: 'Add role',
      removeLabel: 'Remove role',
      options,
      value: [1, 2],
      ...props,
    },
  })

  await waitForNextTick(true)

  return view
}

const value = () => getNode('selectionList')?.value

const openAddField = async (view: Awaited<ReturnType<typeof renderSelectionList>>) => {
  await view.events.click(view.getByRole('button', { name: 'Add role' }))

  return view.findByRole('menu')
}

describe('Form - Field - SelectionList', () => {
  it('lists the selected entries under a heading with their count', async () => {
    const view = await renderSelectionList()

    const list = view.getByRole('list', { name: 'Roles Selected 2' })

    expect(within(list).getAllByRole('listitem')).toHaveLength(2)
    expect(view.getByText('Selected')).toBeInTheDocument()
  })

  it('shows the secondary text of an entry next to its name', async () => {
    const view = await renderSelectionList({ value: [2, 4] })

    const [withNumber, withoutNumber] = view.getAllByRole('listitem')

    expect(withNumber).toHaveTextContent('Customer team lead (2)')
    expect(withoutNumber).toHaveTextContent(/^Logistics dispatch$/)
  })

  it('names the whole row in its tooltip, secondary text included', async () => {
    const view = await renderSelectionList({ value: [2, 4] })

    const [withNumber, withoutNumber] = view.getAllByRole('listitem')

    expect(within(withNumber).getByLabelText('Customer team lead (2)')).toBeInTheDocument()
    expect(within(withoutNumber).getByLabelText('Logistics dispatch')).toBeInTheDocument()
  })

  it('adds an entry by typing part of its name and picking it', async () => {
    const view = await renderSelectionList()

    const menu = await openAddField(view)

    await view.events.type(view.getByRole('searchbox', { name: 'Search…' }), 'logist')

    const candidates = within(menu).getAllByRole('option')

    expect(candidates).toHaveLength(1)

    await view.events.click(candidates[0])
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([1, 2, 4]))
    expect(view.getByRole('list', { name: 'Roles Selected 3' })).toHaveTextContent(
      'Logistics dispatch',
    )
  })

  it('shows the secondary text of a candidate in the add field', async () => {
    const view = await renderSelectionList({ value: [3] })

    const menu = await openAddField(view)

    expect(
      within(menu)
        .getAllByRole('option')
        .map((option) => option.textContent?.trim()),
    ).toEqual(['Customer (12)', 'Customer team lead (2)', 'Logistics dispatch'])
  })

  it('translates the name of a candidate before its secondary text', async () => {
    i18n.setTranslationMap(new Map([['Customer', 'Kunde']]))
    onTestFinished(() => i18n.setTranslationMap(new Map()))

    const view = await renderSelectionList({ value: [2, 3, 4] })

    const menu = await openAddField(view)

    expect(within(menu).getByRole('option')).toHaveTextContent('Kunde (12)')
  })

  it('offers only the candidates not selected yet', async () => {
    const view = await renderSelectionList()

    const menu = await openAddField(view)

    expect(
      within(menu)
        .getAllByRole('option')
        .map((option) => option.textContent?.trim()),
    ).toEqual(['Brandt Facility – Team Leads', 'Logistics dispatch'])
  })

  it('takes the picks over into the list only once the add field closes', async () => {
    const view = await renderSelectionList()

    const menu = await openAddField(view)

    const addField = view.getByRole('combobox', { name: 'Add role' })

    expect(within(addField).queryAllByRole('listitem')).toHaveLength(0)

    await view.events.click(within(menu).getByRole('option', { name: /Logistics dispatch/ }))
    await view.events.click(within(menu).getByRole('option', { name: /Brandt Facility/ }))

    expect(within(addField).getAllByRole('listitem')).toHaveLength(2)
    expect(value()).toEqual([1, 2])
    expect(view.getByRole('list', { name: 'Roles Selected 2' })).toBeInTheDocument()

    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([1, 2, 3, 4]))
    expect(view.getByRole('list', { name: 'Roles Selected 4' })).toBeInTheDocument()
    expect(view.queryByRole('combobox', { name: 'Add role' })).not.toBeInTheDocument()
  })

  it('takes the picks over into the list when the selection is accepted', async () => {
    const view = await renderSelectionList()

    const menu = await openAddField(view)

    await view.events.click(within(menu).getByRole('option', { name: /Logistics dispatch/ }))
    await view.events.click(await within(menu).findByRole('button', { name: 'accept selection' }))

    await waitFor(() => expect(value()).toEqual([1, 2, 4]))
    expect(view.queryByRole('combobox', { name: 'Add role' })).not.toBeInTheDocument()
    expect(await view.findByRole('button', { name: 'Add role' })).toHaveFocus()
  })

  it('drops the picks waiting in the add field when the form is reset', async () => {
    const view = await renderSelectionList()

    const menu = await openAddField(view)

    await view.events.click(within(menu).getByRole('option', { name: /Logistics dispatch/ }))

    reset('selectionList')

    await waitFor(() =>
      expect(view.queryByRole('combobox', { name: 'Add role' })).not.toBeInTheDocument(),
    )

    await openAddField(view)
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(view.getByRole('button', { name: 'Add role' })).toBeInTheDocument())
    expect(value()).toEqual([1, 2])
  })

  it('adds an entry by an attribute the usage named', async () => {
    const view = await renderSelectionList({ filterAttributes: ['shortcut'] })

    const menu = await openAddField(view)

    await view.events.type(view.getByRole('searchbox', { name: 'Search…' }), 'bft')

    await view.events.click(within(menu).getByRole('option', { name: /Brandt Facility/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([1, 2, 3]))
  })

  it('brings the add button back once the add field closes', async () => {
    const view = await renderSelectionList()

    await openAddField(view)

    await view.events.keyboard('{Escape}')

    expect(view.queryByRole('menu')).not.toBeInTheDocument()
    expect(await view.findByRole('button', { name: 'Add role' })).toHaveFocus()
  })

  it('removes an entry in one click', async () => {
    const view = await renderSelectionList()

    const [, secondRemove] = view.getAllByRole('button', { name: 'Remove role' })

    await view.events.click(secondRemove)

    expect(value()).toEqual([1])
    expect(view.getByRole('list', { name: 'Roles Selected 1' })).not.toHaveTextContent(
      'Customer team lead',
    )
  })

  it('names the remove button of a row', async () => {
    const view = await renderSelectionList({ value: [1] })

    expect(view.getByRole('button', { name: 'Remove role' })).toBeInTheDocument()
  })

  it('says there is no entry once the last one is removed', async () => {
    const view = await renderSelectionList({ value: [1] })

    await view.events.click(view.getByRole('button', { name: 'Remove role' }))

    expect(value()).toEqual([])
    expect(view.queryByRole('list')).not.toBeInTheDocument()
    expect(view.getByText('No roles added yet.')).toBeInTheDocument()
    expect(view.getByRole('button', { name: 'Add role' })).toHaveFocus()
  })

  it('offers neither adding nor removing when disabled', async () => {
    const view = await renderSelectionList({ disabled: true })

    expect(view.getAllByRole('listitem')).toHaveLength(2)
    expect(view.queryByRole('button', { name: 'Add role' })).not.toBeInTheDocument()
    expect(view.queryByRole('button', { name: 'Remove role' })).not.toBeInTheDocument()
  })

  it('shows the message of a required field', async () => {
    const view = await renderSelectionList({
      value: [1],
      validation: 'required',
      validationVisibility: 'live',
    })

    await view.events.click(view.getByRole('button', { name: 'Remove role' }))

    expect(await view.findByText('This field is required.')).toBeInTheDocument()
  })

  it('keeps a selected entry that is no longer a candidate when the add field opens', async () => {
    const view = await renderSelectionList({
      value: [1, 99],
      historicalOptions: { 99: 'Retired role' },
    })

    expect(view.getByRole('list')).toHaveTextContent('Retired role')

    await openAddField(view)

    await view.events.click(view.getByRole('option', { name: /Logistics dispatch/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([1, 99, 4]))
  })

  it('keeps a selected entry whose candidate is disabled when the add field opens', async () => {
    const view = await renderSelectionList({
      options: [options[0], { ...options[1], disabled: true }, ...options.slice(2)],
    })

    await openAddField(view)

    await view.events.click(view.getByRole('option', { name: /Logistics dispatch/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([1, 2, 4]))
  })

  it('names a selected entry it knows nothing about by its value', async () => {
    const view = await renderSelectionList({ value: [42] })

    expect(view.getByRole('list')).toHaveTextContent('42 (unknown)')

    await openAddField(view)

    expect(value()).toEqual([42])
  })
})

describe('Form - Field - SelectionList - Filter', () => {
  // The filter is offered from five entries on.
  const filterOptions: SelectionListOption[] = [
    ...options,
    { value: 5, label: 'Field service' },
    { value: 6, label: 'Warehouse staff' },
  ]

  const renderFiltered = (props: Record<string, unknown> = {}) =>
    renderSelectionList({ options: filterOptions, value: [1, 2, 3, 4, 5, 6], ...props })

  const openFilter = async (view: Awaited<ReturnType<typeof renderSelectionList>>) => {
    await view.events.click(view.getByRole('button', { name: 'apply filter' }))

    return view.getByRole('searchbox', { name: 'Filter selected entries' })
  }

  const rows = (view: Awaited<ReturnType<typeof renderSelectionList>>) =>
    view.queryAllByRole('listitem').map((row) => row.textContent?.trim())

  it('narrows the list by name, in any case and without accents', async () => {
    const view = await renderFiltered()

    const filterInput = await openFilter(view)

    expect(filterInput).toHaveFocus()

    await view.events.type(filterInput, 'LÓGIST')

    expect(rows(view)).toEqual(['Logistics dispatch'])
  })

  it('narrows the list by an attribute the usage named, also inside a nested record', async () => {
    const view = await renderSelectionList({
      options: [
        { value: 1, label: 'Customer', shortcut: 'ZZQ' },
        ...filterOptions.slice(2, 5),
        {
          value: 2,
          label: 'Nicole Braun',
          user: {
            id: convertToGraphQLId('User', 2),
            internalId: 2,
            firstname: 'Nicole',
            lastname: 'Braun',
            fullname: 'Nicole Braun',
            email: 'nicole@example.com',
            image: null,
            vip: false,
          },
        },
      ],
      value: [1, 2, 3, 4, 5],
      filterAttributes: ['shortcut', 'user.email'],
    })

    const filterInput = await openFilter(view)

    await view.events.type(filterInput, 'zzq')

    expect(rows(view)).toEqual(['Customer'])

    await view.events.clear(filterInput)
    await view.events.type(filterInput, 'example.com')

    expect(rows(view)).toEqual([expect.stringContaining('Nicole Braun')])
  })

  it('keeps the form value and the dirty state as they are', async () => {
    const view = await renderFiltered()

    await view.events.type(await openFilter(view), 'logist')

    expect(value()).toEqual([1, 2, 3, 4, 5, 6])
    expect(getNode('selectionList')?.context?.state.dirty).toBe(false)
  })

  it('removes only the entry whose remove button was used while filtered', async () => {
    const view = await renderFiltered()

    await view.events.type(await openFilter(view), 'customer')

    expect(rows(view)).toEqual(['Customer (12)', 'Customer team lead (2)'])

    await view.events.click(view.getAllByRole('button', { name: 'Remove role' })[1])

    expect(value()).toEqual([1, 3, 4, 5, 6])
    expect(rows(view)).toEqual(['Customer (12)'])
  })

  it('closes the filter once fewer than five entries are left', async () => {
    const view = await renderFiltered({ value: [1, 2, 3, 4, 5] })

    await view.events.type(await openFilter(view), 'customer')
    await view.events.click(view.getAllByRole('button', { name: 'Remove role' })[1])

    expect(value()).toEqual([1, 3, 4, 5])
    expect(rows(view)).toHaveLength(4)
    expect(
      view.queryByRole('searchbox', { name: 'Filter selected entries' }),
    ).not.toBeInTheDocument()
  })

  it('says so when no selected entry matches', async () => {
    const view = await renderFiltered()

    await view.events.type(await openFilter(view), 'nothing like it')

    expect(view.queryByRole('list')).not.toBeInTheDocument()
    expect(view.getByText('No results found')).toBeInTheDocument()
  })

  it('offers no filter for fewer than five entries', async () => {
    const view = await renderFiltered({ value: [1, 2, 3, 4] })

    expect(view.getByText('Selected')).toBeInTheDocument()
    expect(view.queryByRole('button', { name: 'apply filter' })).not.toBeInTheDocument()
  })

  it('brings all entries back once the filter is closed with Escape', async () => {
    const view = await renderFiltered()

    await view.events.type(await openFilter(view), 'logist')
    await view.events.keyboard('{Escape}')

    expect(rows(view)).toHaveLength(6)
    expect(view.getByRole('button', { name: 'apply filter' })).toBeInTheDocument()
  })

  it('clears the filter when the add field opens', async () => {
    const view = await renderFiltered({ value: [1, 2, 3, 4, 5] })

    await view.events.type(await openFilter(view), 'logist')

    expect(rows(view)).toHaveLength(1)

    await openAddField(view)

    expect(rows(view)).toHaveLength(5)
    expect(
      view.queryByRole('searchbox', { name: 'Filter selected entries' }),
    ).not.toBeInTheDocument()
  })
})

describe('Form - Field - SelectionList - Search', () => {
  const userOption = (internalId: number, firstname: string, lastname: string) =>
    ({
      __typename: 'AutocompleteSearchUserEntry',
      value: internalId,
      label: `${firstname} ${lastname}`,
      labelPlaceholder: [],
      heading: null,
      headingPlaceholder: [],
      disabled: false,
      icon: null,
      user: nullableMock({
        id: convertToGraphQLId('User', internalId),
        internalId,
        firstname,
        lastname,
        fullname: `${firstname} ${lastname}`,
        image: null,
        vip: false,
        createdAt: '2026-11-30T12:00:00Z',
        updatedAt: '2026-11-30T12:00:00Z',
        policy: { update: true, destroy: false },
        organization: {
          __typename: 'Organization',
          id: convertToGraphQLId('Organization', internalId),
          internalId,
          name: `${lastname} Holding`,
          active: true,
          createdAt: '2026-11-30T12:00:00Z',
          updatedAt: '2026-11-30T12:00:00Z',
          policy: { update: true, destroy: false },
        },
      }),
    }) as AutocompleteSearchUserEntry

  const nicole = userOption(2, 'Nicole', 'Braun')
  const erika = userOption(3, 'Erika', 'Mustermann')
  const agent = userOption(4, 'Agent', 'One')

  const renderSearch = (props: Record<string, unknown> = {}) =>
    renderSelectionList({
      label: 'Members',
      emptyLabel: 'No members added yet.',
      addLabel: 'Add member',
      removeLabel: 'Remove member',
      gqlQuery: AutocompleteSearchUserDocument,
      options: [nicole],
      value: [2],
      ...props,
    })

  const search = async (
    view: Awaited<ReturnType<typeof renderSelectionList>>,
    text: string,
    results: AutocompleteSearchUserEntry[],
  ) => {
    mockAutocompleteSearchUserQuery({ autocompleteSearchUser: results })

    await view.events.type(view.getByRole('searchbox', { name: 'Search…' }), text)
    await waitForAutocompleteSearchUserQueryCalls()
  }

  const openSearch = async (view: Awaited<ReturnType<typeof renderSelectionList>>) => {
    await view.events.click(view.getByRole('button', { name: 'Add member' }))

    return view.findByRole('menu')
  }

  it('lists the entries it starts with, with their avatar, without a search', async () => {
    const view = await renderSearch()

    const [row] = view.getAllByRole('listitem')

    expect(row).toHaveTextContent('Nicole Braun')
    expect(within(row).getByRole('img', { name: 'Avatar (Nicole Braun)' })).toBeInTheDocument()
    expect(getGraphQLMockCalls(AutocompleteSearchUserDocument)).toHaveLength(0)
  })

  it('asks for a search text before it lists any candidate', async () => {
    const view = await renderSearch()

    const menu = await openSearch(view)

    expect(menu).toHaveTextContent('Start typing to search…')
    expect(menu).not.toHaveTextContent('Nicole Braun')
  })

  it('adds a user found by the search, and keeps the row after the add field closed', async () => {
    const view = await renderSearch()

    const menu = await openSearch(view)

    await search(view, 'erika', [erika])
    await view.events.click(within(menu).getByRole('option', { name: /Erika Mustermann/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([2, 3]))

    const row = view.getAllByRole('listitem')[1]
    expect(row).toHaveTextContent('Erika Mustermann')
    expect(within(row).getByRole('img', { name: 'Avatar (Erika Mustermann)' })).toBeInTheDocument()
    expect(view.queryByRole('combobox', { name: 'Add member' })).not.toBeInTheDocument()

    await openSearch(view)
    await search(view, 'agent', [agent])
    await view.events.keyboard('{Escape}')

    expect(view.getAllByRole('listitem')[1]).toHaveTextContent('Erika Mustermann')
  })

  it('leaves the users already in the list out of the search results', async () => {
    const view = await renderSearch()

    const menu = await openSearch(view)

    await search(view, 'a', [nicole, erika, agent])

    expect(
      within(menu)
        .getAllByRole('option')
        .map((option) => option.textContent?.trim()),
    ).toEqual([expect.stringContaining('Erika Mustermann'), expect.stringContaining('Agent One')])
  })

  it('removes a user from the list and the value', async () => {
    const view = await renderSearch({ options: [nicole, erika], value: [2, 3] })

    await view.events.click(view.getAllByRole('button', { name: 'Remove member' })[0])

    expect(value()).toEqual([3])
    expect(view.getByRole('list')).not.toHaveTextContent('Nicole Braun')
  })

  it('restores the entries it started with on a form reset', async () => {
    const view = await renderSearch()

    const menu = await openSearch(view)

    await search(view, 'erika', [erika])
    await view.events.click(within(menu).getByRole('option', { name: /Erika Mustermann/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([2, 3]))

    reset('selectionList')

    await waitFor(() => expect(value()).toEqual([2]))
    expect(view.getAllByRole('listitem')).toHaveLength(1)
    expect(view.getByRole('list')).toHaveTextContent('Nicole Braun')
  })

  it('filters a user taken over from the search by an attribute of the user record', async () => {
    // Four users to start with, as the filter is offered from five entries on.
    const others = [userOption(5, 'Anna', 'Lind'), userOption(6, 'Ben', 'Ott'), agent]

    const view = await renderSearch({
      options: [nicole, ...others],
      value: [2, 5, 6, 4],
      filterAttributes: ['user.organization.name'],
    })

    const menu = await openSearch(view)

    await search(view, 'erika', [erika])
    await view.events.click(within(menu).getByRole('option', { name: /Erika Mustermann/ }))
    await view.events.keyboard('{Escape}')

    await waitFor(() => expect(value()).toEqual([2, 5, 6, 4, 3]))

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(
      view.getByRole('searchbox', { name: 'Filter selected entries' }),
      'mustermann holding',
    )

    const rows = view.getAllByRole('listitem')

    expect(rows).toHaveLength(1)
    expect(rows[0]).toHaveTextContent('Erika Mustermann')
  })

  it('passes the extra query parameters of the usage to the search', async () => {
    const view = await renderSearch({ additionalQueryParams: { limit: 7 } })

    await openSearch(view)
    await search(view, 'erika', [erika])

    expect(getGraphQLMockCalls(AutocompleteSearchUserDocument).at(-1)?.variables).toEqual({
      input: expect.objectContaining({ query: 'erika', limit: 7 }),
    })
  })
})
