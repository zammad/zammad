// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { FormKit } from '@formkit/vue'
import { waitFor } from '@testing-library/vue'
import { ref } from 'vue'

import { getGraphQLMockCalls } from '#tests/graphql/builders/mocks.ts'
import { getByIconName } from '#tests/support/components/iconQueries.ts'
import { renderComponent } from '#tests/support/components/index.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import { AutocompleteSearchGenericDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/generic.api.ts'
import {
  mockAutocompleteSearchGenericQuery,
  waitForAutocompleteSearchGenericQueryCalls,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/generic.mocks.ts'
import {
  mockAutocompleteSearchOrganizationMembersQuery,
  mockAutocompleteSearchOrganizationMembersQueryError,
  waitForAutocompleteSearchOrganizationMembersQueryCalls,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/organizationMembers.mocks.ts'
import { i18n } from '#shared/i18n.ts'
import { GraphQLErrorTypes } from '#shared/types/error.ts'

import {
  testMember,
  testOptions,
  testOrganization,
  testOrganizationOption,
} from '#desktop/components/Form/fields/FieldCustomer/__tests__/support/testOptions.ts'

let loadMoreOptions: () => Promise<void>

vi.mock('@vueuse/core', async (importOriginal) => {
  const modules = await importOriginal<typeof import('@vueuse/core')>()

  return {
    ...modules,
    useInfiniteScroll: (_element: unknown, callback: () => Promise<void>) => {
      loadMoreOptions = callback
      return { reset: vi.fn(), isLoading: ref(false) }
    },
  }
})

const wrapperParameters = {
  form: true,
  router: true,
  dialog: true,
  store: true,
}

const testProps = {
  type: 'customer',
  label: 'Select…',
}

describe('Form - Field - Customer - Features', () => {
  it('does not offer the add-email action without explicit opt-in (default)', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
        clearable: true,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    expect(
      wrapper.queryByText('Start typing to search or enter an email address…'),
    ).not.toBeInTheDocument()
    expect(wrapper.getByText('Start typing to search…')).toBeInTheDocument()

    const filterElement = wrapper.getByRole('searchbox')

    mockAutocompleteSearchGenericQuery({ autocompleteSearchGeneric: [] })

    await wrapper.events.type(filterElement, 'foo@bar.tld')
    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByRole('button', { name: 'add new email address' })).not.toBeInTheDocument()
  })

  it('supports adding and removing of new email addresses when allowUnknownEmail is set', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
        clearable: true,
        allowUnknownEmail: true,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    expect(filterElement).toBeInTheDocument()

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: [],
    })

    expect(
      wrapper.queryByText('Start typing to search or enter an email address…'),
    ).toBeInTheDocument()

    await wrapper.events.type(filterElement, 'foo')

    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByRole('button', { name: 'add new email address' })).not.toBeInTheDocument()

    expect(wrapper.getAllByRole('progressbar', { name: 'Content loader' })).toHaveLength(3)

    await wrapper.events.type(filterElement, '@bar.tld')

    await waitForAutocompleteSearchGenericQueryCalls()

    await wrapper.events.click(wrapper.getByRole('button', { name: 'add new email address' }))

    await waitFor(() => {
      expect(wrapper.emitted().inputRaw).toBeTruthy()
    })

    const emittedInput = wrapper.emitted().inputRaw as Array<Array<InputEvent>>

    expect(emittedInput[0][0]).toEqual('foo@bar.tld')

    expect(wrapper.queryByRole('menu')).not.toBeInTheDocument()

    expect(wrapper.getByRole('listitem')).toHaveTextContent('foo@bar.tld')

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    expect(wrapper.getByIconName('check2')).toBeInTheDocument()

    const selectOptions = wrapper.getAllByRole('option')

    expect(selectOptions).toHaveLength(1)

    expect(selectOptions[0]).toHaveTextContent('foo@bar.tld')

    await wrapper.events.keyboard('{Escape}')

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Clear selection' }))

    expect(emittedInput[1][0]).toBeNull()

    expect(wrapper.queryByRole('listitem')).not.toBeInTheDocument()
  })

  it('supports adding a new phone number when allowUnknownPhone is set', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
        clearable: true,
        allowUnknownEmail: true,
        allowUnknownPhone: true,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    expect(
      wrapper.getByText('Start typing to search or enter an email address or phone number…'),
    ).toBeInTheDocument()

    const filterElement = wrapper.getByRole('searchbox')

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: [],
    })

    await wrapper.events.type(filterElement, '+49 30')

    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByRole('button', { name: 'add new phone number' })).not.toBeInTheDocument()

    await wrapper.events.type(filterElement, ' 609854180')

    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByRole('button', { name: 'add new email address' })).not.toBeInTheDocument()

    await wrapper.events.click(wrapper.getByRole('button', { name: 'add new phone number' }))

    await waitFor(() => {
      expect(wrapper.emitted().inputRaw).toBeTruthy()
    })

    const emittedInput = wrapper.emitted().inputRaw as Array<Array<InputEvent>>

    expect(emittedInput[0][0]).toEqual('+49 30 609854180')

    expect(wrapper.getByRole('listitem')).toHaveTextContent('+49 30 609854180')
  })

  it('does not offer a phone number with allowUnknownEmail alone', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
        clearable: true,
        allowUnknownEmail: true,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: [],
    })

    await wrapper.events.type(filterElement, '+49 30 609854180')

    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByRole('button', { name: /add new/ })).not.toBeInTheDocument()
  })
})

describe('Form - Field - Customer - Query', () => {
  it('searches 400 ms after the last keystroke by default', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: testProps,
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: testOptions,
    })

    vi.useFakeTimers()

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'zammad')

    vi.advanceTimersByTime(399)
    await waitForNextTick()

    expect(getGraphQLMockCalls(AutocompleteSearchGenericDocument)).toHaveLength(0)

    vi.advanceTimersByTime(1)
    await waitForNextTick()

    vi.useRealTimers()

    const calls = await waitForAutocompleteSearchGenericQueryCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({ query: 'zammad' })
  })

  it('fetches remote options via GraphQL query', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    expect(filterElement).toBeInTheDocument()

    expect(wrapper.queryByText('Start typing to search…')).toBeInTheDocument()

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: testOptions,
    })

    await wrapper.events.type(filterElement, 'zammad')

    await waitForAutocompleteSearchGenericQueryCalls()

    expect(wrapper.queryByText('Start typing to search…')).not.toBeInTheDocument()

    let selectOptions = wrapper.getAllByTestId('select-item')

    expect(selectOptions).toHaveLength(2)

    expect(selectOptions[0]).toHaveTextContent(
      `${testOptions[0].label} – ${testOptions[0].heading}`,
    )

    expect(selectOptions[1]).toHaveTextContent(
      `${testOptions[1].label} – ${i18n.t(testOptions[1].heading!, ...testOptions[1].headingPlaceholder!)}`,
    )

    expect(getByIconName(selectOptions[1], 'buildings')).toBeInTheDocument()

    mockAutocompleteSearchOrganizationMembersQuery({
      organization: {
        id: testOrganization.id,
        allMembers: {
          edges: [testMember(2, 'Nicole Braun')],
          pageInfo: { endCursor: 'MQ', hasNextPage: false },
        },
      },
    })

    await wrapper.events.click(selectOptions[1])

    await waitFor(() => expect(wrapper.getAllByTestId('select-item')).toHaveLength(1))

    selectOptions = wrapper.getAllByTestId('select-item')

    expect(selectOptions[0]).toHaveTextContent(
      `${testOptions[0].label} – ${testOptions[0].heading}`,
    )

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Back to previous page' }))

    selectOptions = wrapper.getAllByTestId('select-item')

    expect(selectOptions).toHaveLength(2)
  })

  it('replaces local options with selection', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: testOptions,
    })

    await wrapper.events.type(filterElement, 'zammad')

    await waitForAutocompleteSearchGenericQueryCalls()

    wrapper.events.click(wrapper.getAllByRole('option')[0])

    await waitFor(() => {
      expect(wrapper.emitted().inputRaw).toBeTruthy()
    })

    const emittedInput = wrapper.emitted().inputRaw as Array<Array<InputEvent>>

    expect(emittedInput[0][0]).toBe(testOptions[0].value)

    expect(wrapper.queryByRole('menu')).not.toBeInTheDocument()

    expect(wrapper.getByRole('listitem')).toHaveTextContent(testOptions[0].label)

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    expect(wrapper.getByIconName('check2')).toBeInTheDocument()

    const selectOptions = wrapper.getAllByRole('option')

    expect(selectOptions).toHaveLength(1)

    expect(selectOptions[0]).toHaveTextContent(
      `${testOptions[0].label} – ${testOptions[0].heading}`,
    )
  })

  const openOrganization = async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: testOptions,
    })

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'zammad')
    await waitForAutocompleteSearchGenericQueryCalls()

    await wrapper.events.click(
      wrapper.getByRole('option', { name: /Zammad Foundation – 1 people/ }),
    )

    return wrapper
  }

  it('loads the members of an organization page by page', async () => {
    mockAutocompleteSearchOrganizationMembersQuery(({ after }) => ({
      organization: {
        id: testOrganization.id,
        allMembers: after
          ? {
              // A member who left meanwhile shifts the next page, so it repeats a member.
              edges: [testMember(2, 'Nicole Braun'), testMember(3, 'Erika Mustermann')],
              pageInfo: { endCursor: 'Mg', hasNextPage: false },
            }
          : {
              edges: [testMember(2, 'Nicole Braun')],
              pageInfo: { endCursor: 'MQ', hasNextPage: true },
            },
      },
    }))

    const wrapper = await openOrganization()

    let calls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()

    expect(calls.at(-1)?.variables).toEqual({
      organizationId: testOrganization.id,
      first: 25,
    })

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(1))

    expect(wrapper.getByRole('option')).toHaveTextContent('Nicole Braun – Zammad Foundation')

    await loadMoreOptions()

    calls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()

    expect(calls.at(-1)?.variables).toEqual({
      organizationId: testOrganization.id,
      first: 25,
      after: 'MQ',
    })

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(2))

    expect(wrapper.getAllByRole('option')[0]).toHaveTextContent('Nicole Braun')
    expect(wrapper.getAllByRole('option')[1]).toHaveTextContent('Erika Mustermann')

    await loadMoreOptions()

    expect(calls).toHaveLength(2)

    await wrapper.events.click(wrapper.getByRole('option', { name: /Erika Mustermann/ }))

    await waitFor(() => {
      expect(wrapper.emitted().inputRaw).toBeTruthy()
    })

    expect((wrapper.emitted().inputRaw as Array<Array<InputEvent>>)[0][0]).toBe(3)
  })

  it('shows the members loaded so far when an organization is opened again and refreshes them', async () => {
    const firstMembers = Array.from({ length: 25 }, (_, index) =>
      testMember(100 + index, `Member ${100 + index}`),
    )

    let firstPage = {
      edges: firstMembers,
      pageInfo: { endCursor: 'MjU', hasNextPage: true },
    }

    let holdRefresh = false
    let isRefreshHeld = false
    let releaseRefresh = () => {}

    mockAutocompleteSearchOrganizationMembersQuery(async ({ after }) => {
      if (!after && holdRefresh)
        await new Promise<void>((resolve) => {
          isRefreshHeld = true
          releaseRefresh = resolve
        })

      return {
        organization: {
          id: testOrganization.id,
          allMembers: after
            ? {
                edges: [testMember(3, 'Erika Mustermann')],
                pageInfo: { endCursor: 'MjY', hasNextPage: false },
              }
            : firstPage,
        },
      }
    })

    const wrapper = await openOrganization()

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(25))

    await loadMoreOptions()

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(26))

    holdRefresh = true

    // One member left the organization and another one joined in the meantime.
    firstPage = {
      edges: [
        ...firstMembers.slice(1),
        testMember(3, 'Erika Mustermann'),
        testMember(4, 'Max Mustermann'),
      ],
      pageInfo: { endCursor: 'MjY', hasNextPage: false },
    }

    const reopenOrganization = async () => {
      await wrapper.events.click(wrapper.getByRole('button', { name: 'Back to previous page' }))
      await wrapper.events.click(
        wrapper.getByRole('option', { name: /Zammad Foundation – 1 people/ }),
      )
    }

    await reopenOrganization()

    // The members loaded so far show at once, while the refresh is still on the way.
    await waitFor(() => expect(isRefreshHeld).toBe(true))

    expect(wrapper.getAllByRole('option')).toHaveLength(26)
    expect(wrapper.queryByRole('status')).not.toBeInTheDocument()

    // Opening it once more meanwhile waits for the same refresh.
    await reopenOrganization()

    expect(wrapper.getAllByRole('option')).toHaveLength(26)

    releaseRefresh()

    await waitFor(() =>
      expect(wrapper.getAllByRole('option').at(-1)).toHaveTextContent('Max Mustermann'),
    )

    expect(wrapper.getAllByRole('option')).toHaveLength(26)
    expect(wrapper.queryByRole('option', { name: /Member 100/ })).not.toBeInTheDocument()

    const calls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()

    expect(calls).toHaveLength(3)

    // As many members as were loaded already, so the list does not shrink.
    expect(calls.at(-1)?.variables).toEqual({ organizationId: testOrganization.id, first: 26 })
  })

  it('shows and refreshes at most 100 of the members loaded before when an organization is opened again', async () => {
    const lastMemberId = 219

    const membersFrom = (firstMemberId: number) => {
      const ids = Array.from({ length: 60 }, (_, index) => firstMemberId + index).filter(
        (id) => id <= lastMemberId,
      )

      return {
        edges: ids.map((id) => testMember(id, `Member ${id}`)),
        pageInfo: { endCursor: `cursor-${ids.at(-1)}`, hasNextPage: ids.at(-1)! < lastMemberId },
      }
    }

    let failRefresh = false

    mockAutocompleteSearchOrganizationMembersQuery(async ({ after }) => {
      if (!after && failRefresh) throw new Error('Failed to load.')

      return {
        organization: {
          id: testOrganization.id,
          allMembers: membersFrom(after ? Number(after.replace('cursor-', '')) + 1 : 100),
        },
      }
    })

    const wrapper = await openOrganization()

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(60))

    await loadMoreOptions()

    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(120))

    failRefresh = true

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Back to previous page' }))
    await wrapper.events.click(
      wrapper.getByRole('option', { name: /Zammad Foundation – 1 people/ }),
    )

    let calls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()

    await waitFor(() => expect(calls).toHaveLength(3))

    expect(calls.at(-1)?.variables).toEqual({ organizationId: testOrganization.id, first: 100 })

    // A failed refresh keeps the members shown, and more continue after the last of them.
    await waitFor(() => expect(wrapper.getAllByRole('option')).toHaveLength(100))

    expect(wrapper.getAllByRole('option').at(-1)).toHaveTextContent('Member 199')

    await loadMoreOptions()

    calls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()

    expect(calls.at(-1)?.variables).toEqual({
      organizationId: testOrganization.id,
      first: 25,
      after: 'cursor-199',
    })

    await waitFor(() =>
      expect(wrapper.getAllByRole('option').at(-1)).toHaveTextContent('Member 219'),
    )

    expect(wrapper.getAllByRole('option')).toHaveLength(120)
  })

  describe('with another search term while the members of an organization are shown', () => {
    const mockMembers = () =>
      mockAutocompleteSearchOrganizationMembersQuery({
        organization: {
          id: testOrganization.id,
          allMembers: {
            edges: [testMember(3, 'Erika Mustermann')],
            pageInfo: { endCursor: 'Mw', hasNextPage: false },
          },
        },
      })

    const backButton = (wrapper: Awaited<ReturnType<typeof openOrganization>>) =>
      wrapper.queryByRole('button', { name: 'Back to previous page' })

    const openOrganizationWithMembers = async () => {
      mockMembers()

      const wrapper = await openOrganization()

      await waitFor(() =>
        expect(wrapper.getByRole('option')).toHaveTextContent(
          'Erika Mustermann – Zammad Foundation',
        ),
      )

      return wrapper
    }

    it('goes back to the search results and shows the ones of the new search term', async () => {
      const wrapper = await openOrganizationWithMembers()

      const memberCalls = await waitForAutocompleteSearchOrganizationMembersQueryCalls()
      const memberCallCount = memberCalls.length

      mockAutocompleteSearchGenericQuery({
        autocompleteSearchGeneric: [testOptions[0]],
      })

      await wrapper.events.type(wrapper.getByRole('searchbox'), ' nic')

      expect(backButton(wrapper)).not.toBeInTheDocument()

      await waitFor(() =>
        expect(
          getGraphQLMockCalls(AutocompleteSearchGenericDocument).at(-1)?.variables.input,
        ).toMatchObject({ query: 'zammad nic' }),
      )

      await waitFor(() =>
        expect(wrapper.getByRole('option')).toHaveTextContent('Nicole Braun – Zammad Foundation'),
      )

      expect(backButton(wrapper)).not.toBeInTheDocument()
      expect(wrapper.getByRole('searchbox')).toHaveFocus()
      expect(memberCalls).toHaveLength(memberCallCount)
    })

    it('goes back to the search results when the search term is removed', async () => {
      const wrapper = await openOrganizationWithMembers()

      await wrapper.events.clear(wrapper.getByRole('searchbox'))

      expect(backButton(wrapper)).not.toBeInTheDocument()

      await waitFor(() =>
        expect(wrapper.getByRole('option')).toHaveTextContent('Start typing to search…'),
      )
    })

    it('shows the members again when the organization is opened anew', async () => {
      const wrapper = await openOrganizationWithMembers()

      await wrapper.events.type(wrapper.getByRole('searchbox'), 'x')

      await waitFor(() =>
        expect(
          getGraphQLMockCalls(AutocompleteSearchGenericDocument).at(-1)?.variables.input,
        ).toMatchObject({ query: 'zammadx' }),
      )

      await wrapper.events.click(
        await wrapper.findByRole('option', { name: /Zammad Foundation – 1 people/ }),
      )

      await waitFor(() =>
        expect(wrapper.getByRole('option')).toHaveTextContent(
          'Erika Mustermann – Zammad Foundation',
        ),
      )

      expect(backButton(wrapper)).toBeInTheDocument()
    })

    it('keeps the members for a space after the search term, which does not change it', async () => {
      const wrapper = await openOrganizationWithMembers()

      const genericCallCount = getGraphQLMockCalls(AutocompleteSearchGenericDocument).length

      await wrapper.events.type(wrapper.getByRole('searchbox'), ' ')

      await waitFor(() =>
        expect(wrapper.getByRole('option')).toHaveTextContent(
          'Erika Mustermann – Zammad Foundation',
        ),
      )

      expect(backButton(wrapper)).toBeInTheDocument()
      expect(getGraphQLMockCalls(AutocompleteSearchGenericDocument)).toHaveLength(genericCallCount)
    })
  })

  it('does not open an organization without members', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    mockAutocompleteSearchGenericQuery({
      autocompleteSearchGeneric: [{ ...testOrganizationOption, headingPlaceholder: ['0'] }],
    })

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'zammad')
    await waitForAutocompleteSearchGenericQueryCalls()

    await wrapper.events.click(wrapper.getByRole('option'))

    expect(wrapper.queryByRole('button', { name: 'Back to previous page' })).not.toBeInTheDocument()
    expect(wrapper.getByRole('option')).toHaveTextContent('Zammad Foundation')
  })

  it('goes back to the search results when the members cannot be loaded', async () => {
    mockAutocompleteSearchOrganizationMembersQueryError('Failed to load.', {
      type: GraphQLErrorTypes.UnknownError,
    })

    const wrapper = await openOrganization()

    await waitFor(() =>
      expect(useNotifications().notifications.value).toContainEqual(
        expect.objectContaining({ message: 'An error occurred during the operation.' }),
      ),
    )

    expect(wrapper.queryByRole('button', { name: 'Back to previous page' })).not.toBeInTheDocument()
    expect(wrapper.getAllByRole('option')).toHaveLength(2)

    // The focus stays in the dropdown, so it can still be used with the keyboard.
    await waitFor(() => expect(wrapper.getAllByRole('option')[0]).toHaveFocus())
  })

  it('searches with a limit of 25 results per type by default', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(await wrapper.findByLabelText('Select…'))

    mockAutocompleteSearchGenericQuery({ autocompleteSearchGeneric: [] })

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'zammad')

    const calls = await waitForAutocompleteSearchGenericQueryCalls()

    expect(calls.at(-1)?.variables.input).toMatchObject({ limit: 25 })
  })
})
