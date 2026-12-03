// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, expect, it, onTestFinished } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import { mountFormField } from '#tests/browser/utils.ts'

import { EnumTextDirection } from '#shared/graphql/types.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'

const box = (element: Element) => element.getBoundingClientRect()

describe('date field in a right-to-left language', () => {
  it('shows the hours to the left of the minutes', async () => {
    await mountFormField('datetime', { id: 'date', label: 'Date', value: '2026-12-02T08:00:00Z' })

    const root = document.documentElement
    const previousDir = root.getAttribute('dir')

    root.setAttribute('dir', 'rtl')
    useLocaleStore().localeData = { dir: EnumTextDirection.Rtl } as any

    // The locale store outlives the test, the stores reset after it are only those requiring auth.
    onTestFinished(() => {
      useLocaleStore().localeData = null
      if (previousDir === null) root.removeAttribute('dir')
      else root.setAttribute('dir', previousDir)
    })

    await userEvent.click(page.getByLabelText('Date', { exact: true }))
    await userEvent.click(page.getByRole('button', { name: 'Wednesday, December 2nd, 2026' }))

    const hours = page.getByRole('button', { name: 'Open the hours overlay' })
    const minutes = page.getByRole('button', { name: 'Open the minutes overlay' })

    await expect.element(hours).toHaveTextContent('08')
    expect(box(hours.element()).right).toBeLessThan(box(minutes.element()).left)
  })
})
