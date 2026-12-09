// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { FormKit } from '@formkit/vue'
import { waitFor } from '@testing-library/vue'
import { provideApolloClient } from '@vue/apollo-composable'
import { escapeRegExp } from 'lodash-es'
import { createMockClient } from 'mock-apollo-client'

import { renderComponent } from '#tests/support/components/index.ts'

import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import { AutocompleteSearchRecipientDocument } from '#shared/components/Form/fields/FieldRecipient/graphql/queries/autocompleteSearch/recipient.api.ts'

const testOptions: AutoCompleteOption[] = [
  {
    value: 'baz@bar.tld',
    label: 'Baz',
  },
  {
    value: 'qux@bar.tld',
    label: 'Qux',
  },
  {
    value: 'corge@bar.tld',
    label: 'Corge',
  },
]

type AutocompleteSearchRecipientQuery = {
  __typename?: 'Queries'
  autocompleteSearchRecipient: Array<{
    __typename?: 'AutocompleteEntry'
    value: string
    label: string
    labelPlaceholder?: Array<string> | null
    heading?: string | null
    headingPlaceholder?: Array<string> | null
    disabled?: boolean | null
    icon?: string | null
  }>
}

const mockQueryResult = (query: string, limit: number): AutocompleteSearchRecipientQuery => {
  const options: AutoCompleteOption[] = testOptions.map((option) =>
    Object.assign(option, {
      labelPlaceholder: null,
      headingPlaceholder: null,
      disabled: null,
      icon: null,
      __typename: 'AutocompleteEntry',
    }),
  )

  const deaccent = (s: string) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '')

  // Trim and de-accent search keywords and compile them as a case-insensitive regex.
  //   Make sure to escape special regex characters!
  const filterRegex = new RegExp(escapeRegExp(deaccent(query)), 'i')

  // Search across options via their de-accented labels.
  const filteredOptions = options.filter(
    (option) =>
      filterRegex.test(deaccent(option.label)) || filterRegex.test(deaccent(option.heading!)),
  ) as unknown as {
    __typename?: 'AutocompleteEntry'
    value: string
    label: string
    labelPlaceholder?: Array<string> | null
    heading?: string | null
    headingPlaceholder?: Array<string> | null
    disabled?: boolean | null
    icon?: string | null
  }[]

  return {
    autocompleteSearchRecipient: filteredOptions.slice(0, limit ?? 25),
  }
}

const mockClient = (result?: AutocompleteSearchRecipientQuery) => {
  const mockApolloClient = createMockClient()

  mockApolloClient.setRequestHandler(AutocompleteSearchRecipientDocument, (variables) => {
    return Promise.resolve({
      data: result ?? mockQueryResult(variables.query, variables.limit),
    })
  })

  provideApolloClient(mockApolloClient)
}

const wrapperParameters = {
  form: true,
  router: true,
  dialog: true,
  store: true,
}

const testProps = {
  type: 'recipient',
  label: 'Select…',
}

beforeAll(async () => {
  // So we don't need to wait until it loads inside test.
  await import('../../FieldAutoComplete/FieldAutoCompleteInputDialog.vue')
})

// We include only some query-related test cases, as the actual autocomplete component has its own unit test.
describe('Form - Field - Recipient - Features', () => {
  mockClient()

  it('supports selection of unknown values', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    expect(filterElement).toHaveAttribute('placeholder', 'Search or enter email address…')

    await wrapper.events.type(filterElement, 'foo@bar.tld')

    let selectOptions = await wrapper.findAllByRole('option')

    expect(selectOptions).toHaveLength(1)
    expect(selectOptions[0]).toHaveTextContent('foo@bar.tld')

    wrapper.events.click(wrapper.getAllByRole('option')[0])

    await waitFor(() => {
      expect(wrapper.emitted().inputRaw).toBeTruthy()
    })

    const emittedInput = wrapper.emitted().inputRaw as Array<Array<InputEvent>>

    expect(emittedInput[0][0]).toBe('foo@bar.tld')
    expect(wrapper.getByRole('listitem')).toHaveTextContent('foo@bar.tld')

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    selectOptions = wrapper.getAllByRole('option')

    expect(selectOptions).toHaveLength(1)
    expect(selectOptions[0]).toHaveTextContent('foo@bar.tld')
  })

  it('offers the unknown email value only when it is valid', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    await wrapper.events.type(filterElement, 'bar')

    // Invalid email is not offered as an unknown option.
    expect(wrapper.queryAllByRole('option')).toHaveLength(0)

    await wrapper.events.clear(filterElement)

    await wrapper.events.type(filterElement, 'foo@bar.tld')

    const selectOptions = await wrapper.findAllByRole('option')

    expect(selectOptions).toHaveLength(1)
    expect(selectOptions[0]).toHaveTextContent('foo@bar.tld')
  })

  it('supports search and input of contact phone options', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        contact: 'phone',
        debounceInterval: 0,
      },
    })

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    const filterElement = wrapper.getByRole('searchbox')

    expect(filterElement).toHaveAttribute('placeholder', 'Search or enter phone number…')

    await wrapper.events.type(filterElement, 'bar')

    // Invalid phone number is not offered as an unknown option.
    expect(wrapper.queryAllByRole('option')).toHaveLength(0)

    await wrapper.events.clear(filterElement)

    await wrapper.events.type(filterElement, '+499876543210')

    const selectOptions = await wrapper.findAllByRole('option')

    expect(selectOptions).toHaveLength(1)
    expect(selectOptions[0]).toHaveTextContent('+499876543210')
  })
})

describe('Form - Field - Recipient - Selected address in another case', () => {
  beforeAll(() => {
    mockClient({
      autocompleteSearchRecipient: [
        {
          __typename: 'AutocompleteEntry',
          value: 'notify+abcdef@example.com',
          label: 'Nicole Braun',
          labelPlaceholder: null,
          heading: null,
          headingPlaceholder: null,
          disabled: false,
          icon: null,
        },
      ],
    })
  })

  afterAll(() => {
    mockClient()
  })

  it('shows a suggestion for a selected address in another case as selected', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        multiple: true,
        debounceInterval: 0,
        value: ['Notify+AbCdEf@Example.com'],
        options: [{ value: 'Notify+AbCdEf@Example.com', label: 'Notify+AbCdEf@Example.com' }],
      },
    })

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'Nicole')

    const option = await wrapper.findByRole('option', { name: /Nicole Braun/ })

    expect(option).toHaveAttribute('aria-selected', 'true')

    await wrapper.events.click(option)

    // Picking a selected option unselects it instead of adding the address a second time.
    await waitFor(() => {
      const emittedInput = wrapper.emitted().inputRaw as Array<Array<InputEvent>> | undefined

      expect(emittedInput?.at(-1)?.[0]).toEqual([])
    })
  })

  it('offers an address typed as selected only once', async () => {
    const wrapper = renderComponent(FormKit, {
      ...wrapperParameters,
      props: {
        ...testProps,
        multiple: true,
        debounceInterval: 0,
        value: ['Notify+AbCdEf@Example.com'],
        options: [{ value: 'Notify+AbCdEf@Example.com', label: 'Notify+AbCdEf@Example.com' }],
      },
    })

    await wrapper.events.click(wrapper.getByLabelText('Select…'))

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'Notify+AbCdEf@Example.com')

    expect(await wrapper.findByRole('option', { name: /Nicole Braun/ })).toHaveAttribute(
      'aria-selected',
      'true',
    )
    expect(wrapper.getAllByRole('option')).toHaveLength(1)
  })
})
