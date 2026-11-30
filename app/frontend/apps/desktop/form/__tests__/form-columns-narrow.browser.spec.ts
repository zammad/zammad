// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, expect, it } from 'vitest'
import { page } from 'vitest/browser'

import { mountComponent } from '#tests/browser/utils.ts'

import Form from '#shared/components/Form/Form.vue'

import { useSignupForm } from '#desktop/composables/authentication/useSignupForm.ts'
import { useEmailOutboundForm } from '#desktop/entities/channel-email/composables/useEmailOutboundForm.ts'

const fieldOuter = (label: string) =>
  page.getByLabelText(label, { exact: true }).element().closest<HTMLElement>('.formkit-outer')!

// Compares a field with the grid it is placed in, so that a field of any other width is reported with its width.
const fieldWidths = (...labels: string[]) =>
  labels.map((label) => {
    const outer = fieldOuter(label)
    const { width } = outer.getBoundingClientRect()
    const grid = outer.parentElement!
    const { columnGap } = getComputedStyle(grid)
    const gridWidth = grid.getBoundingClientRect().width

    if (Math.abs(width - gridWidth) < 1) return 'full'
    if (Math.abs(width - (gridWidth - Number.parseFloat(columnGap)) / 2) < 1) return 'half'

    return width
  })

const isSameRow = (...labels: string[]) =>
  new Set(labels.map((label) => fieldOuter(label).getBoundingClientRect().top)).size === 1

const mountSignupForm = async (width: string) => {
  const { signupSchema } = useSignupForm()

  await mountComponent(Form, { style: { width }, schema: signupSchema })

  await expect.element(page.getByLabelText('First name')).toBeVisible()
}

const mountEmailOutboundForm = async (width: string) => {
  const { emailOutboundSchema } = useEmailOutboundForm()

  await mountComponent(Form, {
    style: { width },
    schema: emailOutboundSchema,
    flattenFormGroups: ['outbound'],
    initialValues: { adapter: 'smtp' },
    changeFields: { adapter: { options: [{ value: 'smtp', label: 'SMTP' }] } },
  })

  await expect.element(page.getByLabelText('Port')).toBeVisible()
}

describe('two-column forms on narrow containers', () => {
  it('shows the sign-up fields in one column below the medium breakpoint', async () => {
    await mountSignupForm('440px')

    expect(fieldWidths('First name', 'Last name', 'Password', 'Confirm password')).toEqual([
      'full',
      'full',
      'full',
      'full',
    ])
  })

  it('pairs the sign-up fields from the medium breakpoint on', async () => {
    await mountSignupForm('600px')

    expect(fieldWidths('First name', 'Last name', 'Email', 'Password', 'Confirm password')).toEqual(
      ['half', 'half', 'full', 'half', 'half'],
    )
    expect(isSameRow('First name', 'Last name')).toBe(true)
    expect(isSameRow('Password', 'Confirm password')).toBe(true)
  })

  // The SMTP fields sit in a nested grid, which has to be the size container of its fields.
  it('shows the SMTP fields in one column below the medium breakpoint', async () => {
    await mountEmailOutboundForm('440px')

    expect(fieldWidths('Port', 'SSL verification')).toEqual(['full', 'full'])
    expect(
      getComputedStyle(fieldOuter('SSL verification').querySelector('.formkit-wrapper')!).marginTop,
    ).toBe('0px')
  })

  it('pairs the SMTP fields from the medium breakpoint on', async () => {
    await mountEmailOutboundForm('600px')

    expect(fieldWidths('Port', 'SSL verification')).toEqual(['half', 'half'])
    expect(isSameRow('Port', 'SSL verification')).toBe(true)
    expect(
      getComputedStyle(fieldOuter('SSL verification').querySelector('.formkit-wrapper')!).marginTop,
    ).toBe('24px')
  })
})
