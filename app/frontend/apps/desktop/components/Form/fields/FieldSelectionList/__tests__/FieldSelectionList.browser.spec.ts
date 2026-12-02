// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'
import { describe, expect, it } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import { mountFormField } from '#tests/browser/utils.ts'

// The size the story asks the field to handle: 500 candidates, 200 of them selected.
const longName = `Client 1 with a long name: ${'a really long name, '.repeat(20)}`.trim()

const options = [...Array(500).keys()].map((index) => ({
  value: index + 1,
  label: index ? `Client ${index + 1}` : longName,
  department: `Department ${(index % 40) + 100}`,
}))

const selected = [...Array(200).keys()].map((index) => index * 2 + 1)

const list = (count: number) => page.getByRole('list', { name: `Roles Selected ${count}` })

const value = () => getNode('roles')?.value as number[]

// While the filter is open, it has taken the place of the heading, and with it the count of the name.
const rows = () =>
  page
    .getByRole('list', { name: /^Roles/ })
    .getByRole('listitem')
    .elements()
    .map((row) => row.textContent?.trim())

const mountSelectionList = async () => {
  await mountFormField('selectionList', {
    id: 'roles',
    label: 'Roles',
    options,
    value: selected,
    filterAttributes: ['department'],
    emptyLabel: 'No roles added yet.',
    addLabel: 'Add role',
    removeLabel: 'Remove role',
  })

  await expect.element(list(200)).toBeVisible()
}

const openAddField = async () => {
  await userEvent.click(page.getByRole('button', { name: 'Add role' }))

  await expect.element(page.getByRole('menu')).toBeVisible()
}

describe('selection list at full size', () => {
  it('adds an entry by typing part of its name and picking it', async () => {
    await mountSelectionList()
    await openAddField()

    await userEvent.type(page.getByRole('searchbox', { name: 'Search…' }), 'Client 12')
    await userEvent.click(page.getByRole('option', { name: 'Client 12', exact: true }))
    await userEvent.keyboard('{Escape}')

    await expect.element(list(201)).toBeVisible()
    await expect.element(list(201).getByText('Client 12', { exact: true })).toBeInTheDocument()
    await expect.poll(() => value()).toHaveLength(201)
  })

  it('narrows the list with the filter, and leaves the value alone', async () => {
    await mountSelectionList()

    await userEvent.click(page.getByRole('button', { name: 'apply filter' }))
    await userEvent.type(
      page.getByRole('searchbox', { name: 'Filter selected entries' }),
      'Client 11',
    )

    await expect
      .poll(() => rows())
      .toEqual(['Client 11', 'Client 111', 'Client 113', 'Client 115', 'Client 117', 'Client 119'])
    expect(value()).toHaveLength(200)

    await userEvent.keyboard('{Escape}')

    await expect.poll(() => rows()).toHaveLength(200)
  })

  it('removes an entry', async () => {
    await mountSelectionList()

    const row = list(200).getByRole('listitem').first()

    await userEvent.hover(row)
    await userEvent.click(row.getByRole('button', { name: 'Remove role' }))

    await expect.element(list(199)).toBeVisible()
    await expect.poll(() => value()).toHaveLength(199)
    expect(value()).not.toContain(1)
  })

  it('keeps the pills of many picks within their cap and the dropdown within the viewport', async () => {
    await mountSelectionList()
    await openAddField()

    await userEvent.click(page.getByRole('button', { name: 'select all options' }))

    const addField = page.getByRole('combobox', { name: 'Add role' })

    await expect.poll(() => addField.getByRole('listitem').elements().length).toBe(300)

    const pillArea = addField.element().querySelector('.select-scroll-shadows')!
    const fieldBox = addField.element().closest('[data-test-id="field-select"]')!

    expect(pillArea.getBoundingClientRect().height).toBeLessThanOrEqual(85)

    // The dropdown follows the grown field a frame later, so it is measured once it sits below it.
    await expect
      .poll(() =>
        Math.round(
          page.getByRole('menu').element().getBoundingClientRect().top -
            fieldBox.getBoundingClientRect().bottom,
        ),
      )
      .toBe(0)

    const dropdown = page.getByRole('menu').element().getBoundingClientRect()

    expect(dropdown.bottom).toBeLessThanOrEqual(window.innerHeight)
    expect(dropdown.height).toBeGreaterThan(100)
    await expect.element(addField.getByRole('searchbox', { name: 'Search…' })).toBeVisible()
  })

  it('cuts a long name off after one line, with the whole name in its tooltip', async () => {
    await mountSelectionList()

    const [longRow, shortRow] = list(200).getByRole('listitem').elements()

    expect(longRow.getBoundingClientRect().height).toBe(shortRow.getBoundingClientRect().height)
    await expect.element(list(200).getByLabelText(longName)).toBeInTheDocument()
  })

  it('shows the remove button of a row on hover and on keyboard focus only', async () => {
    await mountSelectionList()

    const opacity = (index: number) =>
      getComputedStyle(list(200).getByRole('button', { name: 'Remove role' }).nth(index).element())
        .opacity

    expect(opacity(0)).toBe('0')

    await userEvent.hover(list(200).getByRole('listitem').first())

    await expect.poll(() => opacity(0)).toBe('1')
    expect(opacity(1)).toBe('0')

    list(200).getByRole('button', { name: 'Remove role' }).nth(1).element().focus()

    await expect.poll(() => opacity(1)).toBe('1')
  })
})
