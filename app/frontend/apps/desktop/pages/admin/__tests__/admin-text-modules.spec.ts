// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { within } from '@testing-library/vue'

import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { waitForTextModuleAddMutationCalls } from '#desktop/pages/admin/graphql/mutations/textModuleAdd.mocks.ts'
import {
  mockTextModuleDeleteMutation,
  waitForTextModuleDeleteMutationCalls,
} from '#desktop/pages/admin/graphql/mutations/textModuleDelete.mocks.ts'
import { waitForTextModuleUpdateMutationCalls } from '#desktop/pages/admin/graphql/mutations/textModuleUpdate.mocks.ts'
import { mockTextModuleListQuery } from '#desktop/pages/admin/graphql/queries/textModuleList.mocks.ts'

// The fields of `TextModuleInput`: anything else fails the input validation of the API.
const inputFields = ['active', 'content', 'groupIds', 'keywords', 'name', 'note']

const textModule = (id: number, name: string, groupNames: string[] = [], active = true) => ({
  node: {
    __typename: 'TextModule' as const,
    id: convertToGraphQLId('TextModule', id),
    name,
    keywords: null,
    content: '<p>First line</p><p>second line</p>',
    note: null,
    active,
    groupIds: [],
    groupNames,
    updatedAt: new Date().toISOString(),
  },
  cursor: `cursor-${id}`,
})

const textModuleList = {
  textModuleList: {
    totalCount: 3,
    edges: [
      textModule(1, 'Greeting'),
      textModule(2, 'Farewell', ['Sales::EMEA', 'Users']),
      textModule(3, 'Old Greeting', [], false),
    ],
    pageInfo: { endCursor: 'cursor-2', hasNextPage: false },
  },
}

describe('admin text modules page', () => {
  beforeEach(() => {
    mockPermissions(['admin.text_module'])

    mockTextModuleListQuery(textModuleList)
  })

  it('shows the content as one line and the groups by their path', async () => {
    const view = await visitView('/admin/text-modules')

    const row = (await view.findByText('Farewell')).closest('tr') as HTMLElement

    expect(within(row).getByText('First line second line')).toBeInTheDocument()
    expect(within(row).getByText('Sales › EMEA, Users')).toBeInTheDocument()
  })

  it('keeps the words apart where inline text is followed by a block', async () => {
    mockTextModuleListQuery({
      textModuleList: {
        totalCount: 1,
        edges: [
          {
            ...textModule(1, 'Greeting'),
            node: { ...textModule(1, 'Greeting').node, content: 'Hello<div>world</div>' },
          },
        ],
        pageInfo: { endCursor: 'cursor-1', hasNextPage: false },
      },
    })

    const view = await visitView('/admin/text-modules')

    const row = (await view.findByText('Greeting')).closest('tr') as HTMLElement

    expect(within(row).getByText('Hello world')).toBeInTheDocument()
  })

  it('explains text modules in the description', async () => {
    const view = await visitView('/admin/text-modules')

    await view.events.click(await view.findByRole('button', { name: 'Description' }))

    const flyout = await view.findByRole('complementary', { name: 'Text modules' })

    expect(
      within(flyout).getByText('An inactive text module is no longer offered to agents.'),
    ).toBeInTheDocument()
  })

  it('labels an inactive text module', async () => {
    const view = await visitView('/admin/text-modules')

    const inactiveRow = (await view.findByText('Old Greeting')).closest('tr') as HTMLElement
    const activeRow = view.getByText('Greeting').closest('tr') as HTMLElement

    expect(within(inactiveRow).getByText('Inactive')).toBeInTheDocument()
    expect(within(activeRow).queryByText('Inactive')).not.toBeInTheDocument()
  })

  it('names the list in its search box', async () => {
    const view = await visitView('/admin/text-modules')

    expect(await view.findByRole('searchbox', { name: 'Search text modules…' })).toBeInTheDocument()
  })

  it('keeps the current rows until a search is answered', async () => {
    let answerSearch: ((result: typeof textModuleList) => void) | undefined

    mockTextModuleListQuery(({ search }) =>
      search
        ? new Promise((resolve) => {
            answerSearch = resolve
          })
        : textModuleList,
    )

    const view = await visitView('/admin/text-modules')

    await view.events.type(
      await view.findByRole('searchbox', { name: 'Search text modules…' }),
      'Fare',
    )

    await vi.waitFor(() => expect(answerSearch).toBeDefined())

    expect(view.getByText('Greeting')).toBeInTheDocument()

    answerSearch?.({
      textModuleList: {
        totalCount: 1,
        edges: [textModule(2, 'Farewell')],
        pageInfo: { endCursor: 'cursor-2', hasNextPage: false },
      },
    })

    await vi.waitFor(() => expect(view.queryByText('Greeting')).not.toBeInTheDocument())
    expect(view.getByText('Farewell')).toBeInTheDocument()
  })

  describe('when deleting a text module', () => {
    const openDeleteDialog = async (view: Awaited<ReturnType<typeof visitView>>) => {
      const row = (await view.findByText('Greeting')).closest('tr') as HTMLElement

      await view.events.click(within(row).getByRole('button', { name: 'Action menu button' }))
      await view.events.click(await view.findByRole('button', { name: 'Delete' }))

      return view.findByRole('dialog', { name: 'Delete text module' })
    }

    it('names the text module and what deleting it changes', async () => {
      const view = await visitView('/admin/text-modules')

      const dialog = await openDeleteDialog(view)

      expect(
        within(dialog).getByText(
          'Do you really want to delete the text module "Greeting"? Agents can no longer insert it into replies. Replies which already contain its text stay as they are.',
        ),
      ).toBeInTheDocument()

      await view.events.click(within(dialog).getByRole('button', { name: 'Delete text module' }))

      const calls = await waitForTextModuleDeleteMutationCalls()

      expect(calls.at(-1)?.variables).toEqual({ id: convertToGraphQLId('TextModule', 1) })
    })

    it('names the reason when the server refuses it', async () => {
      mockTextModuleDeleteMutation({
        textModuleDelete: {
          success: null,
          errors: [{ __typename: 'UserError', message: 'It is still in use.', field: null }],
        },
      })

      const view = await visitView('/admin/text-modules')

      const dialog = await openDeleteDialog(view)
      await view.events.click(within(dialog).getByRole('button', { name: 'Delete text module' }))

      expect(await view.findByText('It is still in use.')).toBeInTheDocument()
      expect(view.queryByText('Text module has been deleted.')).not.toBeInTheDocument()
    })

    it('keeps the text module when cancelled', async () => {
      const view = await visitView('/admin/text-modules')

      const dialog = await openDeleteDialog(view)

      await view.events.click(within(dialog).getByRole('button', { name: 'Cancel & go back' }))

      expect(view.queryByRole('dialog', { name: 'Delete text module' })).not.toBeInTheDocument()
      expect(view.getByText('Greeting')).toBeInTheDocument()
      expect(await waitForTextModuleDeleteMutationCalls().catch(() => [])).toHaveLength(0)
    })
  })

  it('sends only text module fields when it saves an edited text module', async () => {
    const view = await visitView('/admin/text-modules')

    await view.events.click(await view.findByText('Greeting'))

    const flyout = await view.findByRole('complementary', { name: 'Edit text module' })

    await view.events.click(within(flyout).getByRole('button', { name: 'Update' }))

    const calls = await waitForTextModuleUpdateMutationCalls()

    expect(inputFields).toEqual(expect.arrayContaining(Object.keys(calls.at(-1)?.variables.input)))
  })

  it('sends only text module fields when it saves a clone', async () => {
    const view = await visitView('/admin/text-modules')

    const row = (await view.findByText('Greeting')).closest('tr') as HTMLElement

    await view.events.click(within(row).getByRole('button', { name: 'Action menu button' }))
    await view.events.click(await view.findByRole('button', { name: 'Clone' }))

    const flyout = await view.findByRole('complementary', { name: 'New text module' })

    await view.events.click(within(flyout).getByRole('button', { name: 'Create' }))

    const calls = await waitForTextModuleAddMutationCalls()

    expect(inputFields).toEqual(expect.arrayContaining(Object.keys(calls.at(-1)?.variables.input)))
  })
})
