// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'
import { FormKit } from '@formkit/vue'
import { fireEvent } from '@testing-library/vue'

import { renderComponent } from '#tests/support/components/index.ts'
import { initializePiniaStore } from '#tests/support/components/renderComponent.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import { EnumTextDirection } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'
import { useLocaleStore } from '#shared/stores/locale.ts'

const now = new Date('2021-04-13T11:10:00Z')

const renderDateField = async (props: Record<string, unknown> = {}) => {
  return renderComponent(FormKit, {
    props: {
      type: 'date',
      name: 'date',
      label: 'Date',
      id: 'date',
      ...props,
    },
    form: true,
  })
}

const emittedValues = (view: Awaited<ReturnType<typeof renderDateField>>) =>
  (view.emitted().inputRaw as Array<Array<unknown>>)?.map((args) => args[0])

const caretAtStart = { initialSelectionStart: 0, initialSelectionEnd: 0 }

const openPanel = async (view: Awaited<ReturnType<typeof renderDateField>>) => {
  await view.events.click(view.getByRole('button', { name: /^(Choose|Change) date/ }))
}

const mockGroupsWidth = (view: Awaited<ReturnType<typeof renderDateField>>) => {
  const groups = view.container.querySelector('[data-test-id="field-date-groups"]')!

  vi.spyOn(groups, 'getBoundingClientRect').mockReturnValue({
    width: 80,
    left: 10,
    right: 90,
  } as DOMRect)
}

// A click at a horizontal position, which user-event cannot set.
const clickInputAt = async (input: HTMLInputElement, clientX: number) => {
  await fireEvent.mouseDown(input)

  input.focus()
  input.setSelectionRange(0, 0)

  await fireEvent.click(input, { clientX })
  await waitForNextTick()
}

// The announcer writes its message a moment after the call.
const announced = () => {
  vi.advanceTimersByTime(100)

  return document.getElementById('announcer-message')?.textContent
}

describe('Fields - FieldDate', () => {
  beforeEach(() => {
    vi.useFakeTimers().setSystemTime(now)
    i18n.setTranslationMap(new Map())
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  describe('type "date"', () => {
    it('shows the format and commits a picked day', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('YYYY-MM-DD')

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Monday, April 12th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-12'])
      expect(input).toHaveDisplayValue('2021-04-12')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('commits a typed date', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-12', caretAtStart)

      expect(emittedValues(view)).toEqual(['2021-04-12'])
      expect(input).toHaveDisplayValue('2021-04-12')
    })

    it('picks today with the button', async () => {
      const view = await renderDateField()

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Today' }))

      expect(emittedValues(view)).toEqual(['2021-04-13'])
      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-13')
    })

    it('renders the initial value and clears it', async () => {
      const view = await renderDateField({ value: '2020-02-10', clearable: true })

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('2020-02-10')

      await view.events.click(view.getByRole('button', { name: 'Clear the value' }))

      expect(emittedValues(view)).toEqual([null])
      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('names the clear and the open button with a tooltip', async () => {
      const view = await renderDateField({ value: '2020-02-10', clearable: true })

      await view.events.hover(view.getByRole('button', { name: 'Clear the value' }))
      vi.advanceTimersByTime(1000)

      expect(view.getByRole('tooltip', { hidden: true })).toHaveTextContent('Clear the value')

      await view.events.hover(view.getByRole('button', { name: 'Change date, 2020-02-10' }))
      vi.advanceTimersByTime(1000)

      expect(view.getByRole('tooltip', { hidden: true })).toHaveTextContent(
        'Change date, 2020-02-10',
      )
    })

    it('offers no clear button while disabled', async () => {
      const view = await renderDateField({ value: '2020-02-10', clearable: true, disabled: true })

      expect(view.queryByRole('button', { name: 'Clear the value' })).not.toBeInTheDocument()
    })

    it('does not accept input or open the panel while disabled', async () => {
      const view = await renderDateField({ disabled: true })

      const input = view.getByLabelText('Date')

      expect(input).toBeDisabled()

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('disables the days after today with pastOnly', async () => {
      const view = await renderDateField({ pastOnly: true })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Wednesday, April 14th, 2021' }))

      expect(emittedValues(view)).toBeUndefined()

      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13'])
    })

    it('disables the days before today with futureOnly', async () => {
      const view = await renderDateField({ futureOnly: true })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Monday, April 12th, 2021' }))

      expect(emittedValues(view)).toBeUndefined()

      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13'])
    })

    it('refuses a typed date outside the bounds and empties it when the field is left', async () => {
      const view = await renderDateField({ futureOnly: true, value: '2021-04-20' })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-12', caretAtStart)

      expect(input).toHaveDisplayValue('2021-04-12')
      expect(emittedValues(view)).toBeUndefined()

      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(emittedValues(view)).toEqual([null])
      expect(announced()).toBe('The entry was not a valid date and has been cleared.')
    })

    it('follows a changed bound', async () => {
      const view = await renderDateField({ maxDate: '2021-04-14' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view)).toBeUndefined()

      await view.events.keyboard('{Escape}')
      await view.rerender({ maxDate: '2021-04-15' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-15'])
    })

    it('reformats the field in place when the locale changes', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('2021-04-12')

      i18n.setTranslationMap(new Map([['FORMAT_DATE', 'dd.mm.yyyy']]))
      await waitForNextTick()

      expect(view.getByLabelText('Date')).toBe(input)
      expect(input).toHaveDisplayValue('12.04.2021')
      expect(emittedValues(view)).toBeUndefined()
    })

    it('is a spinbutton of the group being edited', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByRole('spinbutton', { name: 'Date Year' })

      expect(input).toHaveAttribute('aria-valuemin', '1')
      expect(input).toHaveAttribute('aria-valuemax', '9999')
      expect(input).toHaveAttribute('aria-valuenow', '2021')
      expect(input).toHaveAttribute('aria-valuetext', '2021')

      await view.events.pointer({ target: input, offset: 0, keys: '[MouseLeft]' })
      await view.events.keyboard('{ArrowRight}')

      expect(input).toHaveAccessibleName('Date Month')
      expect(input).toHaveAttribute('aria-valuemin', '1')
      expect(input).toHaveAttribute('aria-valuemax', '12')
      expect(input).toHaveAttribute('aria-valuenow', '4')
      expect(input).toHaveAttribute('aria-valuetext', '04')
      expect(announced()).toBe('Month, 04')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveAttribute('aria-valuenow', '5')
      expect(announced()).toBe('Month, 05')

      await view.events.keyboard('{Backspace}')

      expect(input).not.toHaveAttribute('aria-valuenow')
      expect(input).toHaveAttribute('aria-valuetext', 'not set')
      expect(announced()).toBe('Month, not set')

      await view.events.keyboard('0230')
      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(announced()).toBe('The entry was not a valid date and has been cleared.')
    })
  })

  describe('type "datetime"', () => {
    it('shows the format and commits a typed timestamp', async () => {
      const view = await renderDateField({ type: 'datetime' })

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('YYYY-MM-DD hh:mm')

      await view.events.type(input, '2021-04-13 11:10', caretAtStart)

      expect(emittedValues(view)).toEqual(['2021-04-13T11:10:00Z'])
      expect(input).toHaveDisplayValue('2021-04-13 11:10')
    })

    it('keeps the morning default on the day of a maximum without a time', async () => {
      const view = await renderDateField({ type: 'datetime', maxDate: '2021-04-15' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-15T08:00:00Z'])
    })

    it('defaults the time of a picked day to the morning and goes on to the time panel', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-15T08:00:00Z'])
      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-15 08:00')
      expect(view.getByLabelText('Hours')).toHaveDisplayValue('08')
    })

    it('picks today with the button', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Today' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T08:00:00Z'])
    })

    it('defaults an empty time to the morning when the field is left', async () => {
      const view = await renderDateField({ type: 'datetime' })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-15', caretAtStart)
      await view.events.click(document.body)

      expect(emittedValues(view)).toEqual(['2021-04-15T08:00:00Z'])
      expect(input).toHaveDisplayValue('2021-04-15 08:00')
    })

    it('falls back to the current time when 08:00 today is already past, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Monday, April 12th, 2021' }))

      expect(emittedValues(view)).toBeUndefined()

      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T11:10:00Z'])
      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-13 11:10')
    })

    it('falls back to the current time when 08:00 passed after mounting, if futureOnly present', async () => {
      vi.setSystemTime(new Date('2021-04-13T07:00:00Z'))

      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      vi.setSystemTime(new Date('2021-04-13T09:00:00Z'))

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T09:00:00Z'])
    })

    it('falls back to the current time when 08:00 today is still ahead, if pastOnly present', async () => {
      vi.setSystemTime(new Date('2021-04-13T06:30:00Z'))

      const view = await renderDateField({ type: 'datetime', pastOnly: true })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T06:30:00Z'])
      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-13 06:30')
    })

    it('keeps a typed time of today inside the bounds, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-13 08:00', caretAtStart)

      expect(emittedValues(view)).toEqual(['2021-04-13T11:10:00Z'])
      expect(input).toHaveDisplayValue('2021-04-13 11:10')
      expect(announced()).toBe('Minutes, 10')
    })

    it.each([
      { name: 'earlier today', value: '2021-04-13T08:00:00Z', shown: '2021-04-13 08:00' },
      { name: 'on an earlier day', value: '2021-04-12T08:00:00Z', shown: '2021-04-12 08:00' },
      { name: 'with seconds', value: '2021-04-12T08:00:30Z', shown: '2021-04-12 08:00' },
    ])(
      'keeps an expired value $name that was only visited, if futureOnly present',
      async ({ value, shown }) => {
        const view = await renderDateField({ type: 'datetime', futureOnly: true, value })

        const input = view.getByLabelText('Date')

        await view.events.click(input)
        await view.events.click(document.body)

        expect(emittedValues(view)).toBeUndefined()
        expect(input).toHaveDisplayValue(shown)
        expect(announced()).not.toBe('The entry was not a valid date and has been cleared.')
      },
    )

    it('shows the stored value once the field is left when a typed time is moved onto it, if futureOnly present', async () => {
      const view = await renderDateField({
        type: 'datetime',
        futureOnly: true,
        value: '2021-04-13T11:10:00Z',
      })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-13 08:00', caretAtStart)

      expect(emittedValues(view)).toBeUndefined()
      expect(input).toHaveDisplayValue('2021-04-13 08:00')

      await view.events.click(document.body)

      expect(emittedValues(view)).toBeUndefined()
      expect(input).toHaveDisplayValue('2021-04-13 11:10')
    })

    it('keeps a typed hour moved onto the stored value for the half of the day, if futureOnly present', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({
        type: 'datetime',
        futureOnly: true,
        value: '2021-04-13T11:10:00Z',
      })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 12, keys: '[MouseLeft]' })
      await view.events.keyboard('8')

      expect(emittedValues(view)).toBeUndefined()
      expect(input).toHaveDisplayValue('04/13/2021 08:10 am')

      await view.events.keyboard('{ArrowRight}p')

      expect(emittedValues(view)).toEqual(['2021-04-13T20:10:00Z'])

      await view.events.click(document.body)

      expect(emittedValues(view)).toEqual(['2021-04-13T20:10:00Z'])
      expect(input).toHaveDisplayValue('04/13/2021 08:10 pm')
    })

    it('keeps an edited time inside the bounds once the field is left, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-13 11:15', caretAtStart)

      expect(emittedValues(view)).toEqual(['2021-04-13T11:15:00Z'])

      vi.setSystemTime(new Date('2021-04-13T11:20:00Z'))

      await view.events.click(document.body)

      expect(emittedValues(view)).toEqual(['2021-04-13T11:15:00Z', '2021-04-13T11:20:00Z'])
      expect(input).toHaveDisplayValue('2021-04-13 11:20')
    })

    it('keeps an expired value set from outside while the field was edited, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      const input = view.getByLabelText('Date')

      await view.events.type(input, '2021-04-13 11:15', caretAtStart)

      getNode('date')?.input('2021-04-12T08:00:00Z', false)
      await waitForNextTick()

      expect(input).toHaveDisplayValue('2021-04-12 08:00')

      await view.events.click(document.body)

      expect(emittedValues(view)).toEqual(['2021-04-13T11:15:00Z', '2021-04-12T08:00:00Z'])
      expect(input).toHaveDisplayValue('2021-04-12 08:00')
    })

    it('keeps the time of an expired value for a day picked alongside the input, if futureOnly present', async () => {
      const view = await renderDateField({
        type: 'datetime',
        futureOnly: true,
        value: '2021-04-13T08:00:00Z',
      })

      const input = view.getByLabelText('Date') as HTMLInputElement
      const groups = view.container.querySelector('[data-test-id="field-date-groups"]')!

      vi.spyOn(groups, 'getBoundingClientRect').mockReturnValue({
        width: 80,
        right: 90,
      } as DOMRect)

      input.focus()
      input.setSelectionRange(0, 0)
      await fireEvent.click(input, { clientX: 200 })
      await waitForNextTick()

      await view.events.click(view.getByRole('button', { name: 'Wednesday, April 14th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-14T08:00:00Z'])
      expect(input).toHaveDisplayValue('2021-04-14 08:00')
    })

    it.each([
      {
        name: 'without milliseconds',
        value: '2024-07-08T11:00:00Z',
        display: '2024-07-08 11:00',
      },
      {
        name: 'with milliseconds',
        value: '2024-07-08T11:00:00.000Z',
        display: '2024-07-08 11:00',
      },
    ])('renders passed value - $name', async ({ value, display }) => {
      const view = await renderDateField({ type: 'datetime', value })

      expect(view.getByLabelText('Date')).toHaveDisplayValue(display)
    })

    it('renders AM/PM, if needed', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({ type: 'datetime' })

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('MM/DD/YYYY hh:mm pp')

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Today' }))

      expect(input).toHaveDisplayValue('04/13/2021 08:00 am')
    })
  })

  describe('text input', () => {
    it('shows the format as overlay and commits a typed date', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('YYYY-MM-DD')

      await view.events.type(input, '2021-04-12', {
        initialSelectionStart: 0,
        initialSelectionEnd: 0,
      })

      expect(emittedValues(view)).toEqual(['2021-04-12'])
      expect(input).toHaveDisplayValue('2021-04-12')
    })

    it('mutes the groups without a value', async () => {
      const view = await renderDateField()

      const groups = () =>
        Array.from(view.container.querySelectorAll('[data-test-id="field-date-groups"] span')).map(
          (group) => [group.textContent, group.classList.contains('text-stone-200')],
        )

      expect(groups()).toEqual([
        ['YYYY', true],
        ['-', true],
        ['MM', true],
        ['-', true],
        ['DD', true],
      ])

      await view.events.type(view.getByLabelText('Date'), '202104', {
        initialSelectionStart: 0,
        initialSelectionEnd: 0,
      })

      expect(groups()).toEqual([
        ['2021', false],
        ['-', false],
        ['04', false],
        ['-', true],
        ['DD', true],
      ])
    })
  })

  describe('groups', () => {
    const selection = (input: HTMLElement) => [
      (input as HTMLInputElement).selectionStart,
      (input as HTMLInputElement).selectionEnd,
    ]

    it('selects the group under the caret and moves between groups with the arrow keys', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 9, keys: '[MouseLeft]' })

      expect(selection(input)).toEqual([8, 10])

      await view.events.keyboard('{ArrowLeft}')

      expect(selection(input)).toEqual([5, 7])

      await view.events.keyboard('{ArrowLeft}')

      expect(selection(input)).toEqual([0, 4])

      await view.events.keyboard('{End}')

      expect(selection(input)).toEqual([8, 10])
    })

    it('keeps a stretch selected by hand, so it can be copied', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer([
        { target: input, offset: 0, keys: '[MouseLeft>]' },
        { offset: 10 },
        { keys: '[/MouseLeft]' },
      ])

      expect(selection(input)).toEqual([0, 10])
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })

      expect(selection(input)).toEqual([5, 7])
    })

    it('selects the first group when focused with the keyboard', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      await view.events.tab()

      expect(selection(view.getByLabelText('Date'))).toEqual([0, 4])
    })

    it('edits one group at a time and moves on once it is complete', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('7')

      expect(input).toHaveDisplayValue('2021-07-12')
      expect(emittedValues(view).at(-1)).toBe('2021-07-12')
      expect(selection(input)).toEqual([8, 10])

      await view.events.keyboard('31')

      expect(input).toHaveDisplayValue('2021-07-31')
      expect(emittedValues(view).at(-1)).toBe('2021-07-31')

      await view.events.keyboard('{Home}1999')

      expect(input).toHaveDisplayValue('1999-07-31')
      expect(emittedValues(view).at(-1)).toBe('1999-07-31')
      expect(selection(input)).toEqual([5, 7])
    })

    it('waits for a second digit while the group allows one', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('1')

      expect(input).toHaveDisplayValue('2021-01-12')
      expect(selection(input)).toEqual([5, 7])
      expect(emittedValues(view)).toBeUndefined()

      await view.events.keyboard('2')

      expect(input).toHaveDisplayValue('2021-12-12')
      expect(selection(input)).toEqual([8, 10])
      expect(emittedValues(view)).toEqual(['2021-12-12'])
    })

    it('empties the field when it is left with a partial date', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('{Backspace}')

      expect(input).toHaveDisplayValue('2021-MM-12')

      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(emittedValues(view)).toEqual([null])
    })

    it('empties the field when it is left with an impossible date', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('0230')

      expect(emittedValues(view).at(-1)).toBe('2021-02-12')

      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(emittedValues(view).at(-1)).toBeNull()
    })

    it('completes a short year with the century when its group is left', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 1, keys: '[MouseLeft]' })
      await view.events.keyboard('99{ArrowRight}')

      expect(input).toHaveDisplayValue('1999-04-12')
      expect(emittedValues(view).at(-1)).toBe('1999-04-12')

      await view.events.keyboard('{Home}5{Tab}')

      expect(input).toHaveDisplayValue('2005-04-12')
      expect(emittedValues(view).at(-1)).toBe('2005-04-12')

      await view.events.keyboard('{Home}70-')

      expect(input).toHaveDisplayValue('2070-04-12')
      expect(emittedValues(view).at(-1)).toBe('2070-04-12')

      await view.events.keyboard('{Home}71')
      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('1971-04-12')
      expect(emittedValues(view).at(-1)).toBe('1971-04-12')
    })

    it('completes a short year ahead of now with futureOnly', async () => {
      const view = await renderDateField({ value: '2021-04-12', futureOnly: true })
      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 1, keys: '[MouseLeft]' })
      await view.events.keyboard('20{ArrowRight}')

      expect(input).toHaveDisplayValue('2120-04-12')
    })

    it('completes a short year behind now with pastOnly', async () => {
      const view = await renderDateField({ value: '2021-04-12', pastOnly: true })
      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 1, keys: '[MouseLeft]' })
      await view.events.keyboard('22{ArrowRight}')

      expect(input).toHaveDisplayValue('1922-04-12')
    })

    it('applies a half-typed group when the field is left', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('1')

      expect(emittedValues(view)).toBeUndefined()

      await view.events.tab()

      expect(emittedValues(view)).toEqual(['2021-01-12'])
    })

    it('keeps the current value until an impossible date is corrected', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('0230')

      expect(input).toHaveDisplayValue('2021-02-30')
      expect(emittedValues(view).at(-1)).toBe('2021-02-12')

      await view.events.keyboard('28')

      expect(input).toHaveDisplayValue('2021-02-28')
      expect(emittedValues(view).at(-1)).toBe('2021-02-28')
    })

    it('steps a group with the up and down keys', async () => {
      const view = await renderDateField({ value: '2021-12-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2021-01-12')
      expect(emittedValues(view).at(-1)).toBe('2021-01-12')

      await view.events.keyboard('{ArrowDown}{ArrowDown}')

      expect(input).toHaveDisplayValue('2021-11-12')
      expect(selection(input)).toEqual([5, 7])
    })

    it('steps the day within the days of the month entered', async () => {
      const view = await renderDateField({ value: '2027-02-28' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 9, keys: '[MouseLeft]' })

      expect(input).toHaveAttribute('aria-valuemax', '28')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2027-02-01')
      expect(emittedValues(view).at(-1)).toBe('2027-02-01')

      await view.events.keyboard('{ArrowDown}')

      expect(input).toHaveDisplayValue('2027-02-28')
      expect(emittedValues(view).at(-1)).toBe('2027-02-28')

      await view.events.keyboard('{Home}{ArrowUp}{End}{ArrowUp}')

      expect(input).toHaveDisplayValue('2028-02-29')
      expect(emittedValues(view).at(-1)).toBe('2028-02-29')
      expect(input).toHaveAttribute('aria-valuemax', '29')

      await view.events.keyboard('{ArrowLeft}{ArrowUp}{ArrowUp}{ArrowRight}')

      expect(input).toHaveDisplayValue('2028-04-29')
      expect(input).toHaveAttribute('aria-valuemax', '30')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2028-04-30')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2028-04-01')
      expect(emittedValues(view).at(-1)).toBe('2028-04-01')
    })

    it('steps the day up to the most days the month can have until it is entered fully', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.tab()
      await view.events.keyboard('{ArrowRight}02{ArrowDown}')

      expect(input).toHaveDisplayValue('YYYY-02-29')

      await view.events.keyboard('{Backspace}{ArrowLeft}{Backspace}{ArrowRight}{ArrowDown}')

      expect(input).toHaveDisplayValue('YYYY-MM-31')
    })

    it('steps a typed day the month does not have back into the month', async () => {
      const view = await renderDateField({ value: '2027-02-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 9, keys: '[MouseLeft]' })
      await view.events.keyboard('30')

      expect(input).toHaveDisplayValue('2027-02-30')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2027-02-01')
      expect(emittedValues(view).at(-1)).toBe('2027-02-01')

      await view.events.keyboard('30{ArrowDown}')

      expect(input).toHaveDisplayValue('2027-02-28')
      expect(emittedValues(view).at(-1)).toBe('2027-02-28')
    })

    it('steps a pasted month out of range like before', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('2027-99-12')

      expect(input).toHaveDisplayValue('2027-99-12')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('{ArrowDown}')

      expect(input).toHaveDisplayValue('2027-01-12')
      expect(emittedValues(view).at(-1)).toBe('2027-01-12')
    })

    it('steps an empty year from the current one', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.tab()
      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('2021-MM-DD')

      await view.events.keyboard('{Backspace}{ArrowDown}')

      expect(input).toHaveDisplayValue('2021-MM-DD')
    })

    it('clears one group with backspace and the value once every group is empty', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 6, keys: '[MouseLeft]' })
      await view.events.keyboard('{Backspace}')

      expect(input).toHaveDisplayValue('2021-MM-12')
      expect(emittedValues(view)).toBeUndefined()

      await view.events.keyboard('{ArrowLeft}{Backspace}{End}{Delete}')

      expect(input).toHaveDisplayValue('YYYY-MM-DD')
      expect(emittedValues(view)).toEqual([null])
    })

    it('spreads pasted input over the groups', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('2021-04-12')

      expect(input).toHaveDisplayValue('2021-04-12')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12')

      await view.events.paste('5/6/2022')

      expect(input).toHaveDisplayValue('2021-04-12')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12')

      await view.events.paste('2022-06-05T10:00:00Z')

      expect(input).toHaveDisplayValue('2022-06-05')
      expect(emittedValues(view).at(-1)).toBe('2022-06-05')
    })

    it('completes a pasted short year like a typed one', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('22-06-05')

      expect(input).toHaveDisplayValue('2022-06-05')
      expect(emittedValues(view).at(-1)).toBe('2022-06-05')

      await view.events.paste('21/4/12')

      expect(input).toHaveDisplayValue('2021-04-12')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12')
    })

    it('spreads a pasted date without separators over the groups', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATE', 'dd.mm.yyyy']]))

      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('27052026')

      expect(input).toHaveDisplayValue('27.05.2026')
      expect(emittedValues(view).at(-1)).toBe('2026-05-27')

      await view.events.paste('120421')

      expect(input).toHaveDisplayValue('12.04.2021')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12')
    })

    it('spreads a pasted date and time without separators over the groups', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({ type: 'datetime' })

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('052720260230 pm')

      expect(input).toHaveDisplayValue('05/27/2026 02:30 pm')
      expect(emittedValues(view).at(-1)).toBe('2026-05-27T14:30:00Z')
    })

    it('ignores a paste with more digits than the groups take', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATE', 'dd.mm.yyyy']]))

      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.paste('270520261')

      expect(input).toHaveDisplayValue('12.04.2021')
      expect(emittedValues(view)).toBeUndefined()
    })

    it('moves through the groups with tab and leaves the field after the last one', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.tab()

      expect(selection(input)).toEqual([0, 4])

      await view.events.tab()

      expect(selection(input)).toEqual([5, 7])

      await view.events.tab()
      await view.events.tab()

      expect(input).not.toHaveFocus()

      await view.events.tab({ shift: true })

      expect(input).toHaveFocus()
      expect(selection(input)).toEqual([8, 10])
    })

    it('edits the time groups of a 12-hour clock', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({
        type: 'datetime',
        value: '2021-04-12T09:30:00Z',
      })

      const input = view.getByLabelText('Date')

      expect(input).toHaveDisplayValue('04/12/2021 09:30 am')

      await view.events.pointer({ target: input, offset: 12, keys: '[MouseLeft]' })
      await view.events.keyboard('7')

      expect(input).toHaveDisplayValue('04/12/2021 07:30 am')
      expect(selection(input)).toEqual([14, 16])

      await view.events.keyboard('05p')

      expect(input).toHaveDisplayValue('04/12/2021 07:05 pm')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12T19:05:00Z')

      await view.events.keyboard('{ArrowUp}')

      expect(input).toHaveDisplayValue('04/12/2021 07:05 am')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12T07:05:00Z')

      await view.events.keyboard('{ArrowLeft}{Backspace}{ArrowLeft}9')
      await view.events.click(document.body)

      expect(input).toHaveDisplayValue('04/12/2021 09:00 am')
      expect(emittedValues(view).at(-1)).toBe('2021-04-12T09:00:00Z')
    })
  })

  describe('panel', () => {
    it('opens with the button, commits a picked day and closes', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      const dialog = view.getByRole('dialog', { name: 'Choose date' })

      expect(dialog).toBeInTheDocument()
      expect(dialog).toHaveClass('min-w-68')
      expect(view.getByRole('grid', { name: 'April 2021' })).toBeInTheDocument()
      expect(view.getAllByRole('columnheader')[0]).toHaveTextContent('Mo')

      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-15'])
      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-15')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      expect(view.getByRole('button', { name: 'Change date, 2021-04-15' })).toBeInTheDocument()
    })

    it('is operated with the keyboard', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.click(input)
      await view.events.keyboard('{Alt>}{ArrowDown}{/Alt}')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toBeInTheDocument()
      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')

      await view.events.keyboard('{ArrowRight}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Wednesday, April 14th, 2021')
      expect(document.activeElement).toHaveClass('outline-blue-800')

      await view.events.keyboard('{ArrowDown}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Wednesday, April 21st, 2021')

      await view.events.tab()

      expect(document.activeElement).toHaveAccessibleName('Today')

      await view.events.tab({ shift: true })

      expect(document.activeElement).toHaveAccessibleName('Wednesday, April 21st, 2021')

      await view.events.keyboard('{Enter}')

      expect(emittedValues(view)).toEqual(['2021-04-21'])
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      expect(input).toHaveFocus()
    })

    it('navigates with the header into other months, years and decades', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))
      await view.events.click(view.getByRole('button', { name: 'Next month' }))

      expect(view.getByRole('grid', { name: 'May 2021' })).toBeInTheDocument()

      await view.events.click(view.getByRole('button', { name: 'Open the months overlay' }))

      expect(view.getByRole('grid', { name: 'The month picker' })).toBeInTheDocument()

      await view.events.click(view.getByRole('button', { name: 'Open the years overlay' }))

      expect(view.getByRole('grid', { name: 'The year picker' })).toBeInTheDocument()
      expect(view.getByRole('button', { name: '2020 – 2029' })).toBeDisabled()

      await view.events.click(view.getByRole('button', { name: 'Next decade' }))
      await view.events.click(view.getByRole('button', { name: '2033' }))
      await view.events.click(view.getByRole('button', { name: 'February 2033' }))

      expect(view.getByRole('grid', { name: 'February 2033' })).toBeInTheDocument()

      await view.events.click(view.getByRole('button', { name: 'Monday, February 14th, 2033' }))

      expect(emittedValues(view)).toEqual(['2033-02-14'])
    })

    it('honors the week start', async () => {
      const view = await renderDateField({ weekStart: 0 })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.getByRole('grid', { name: 'April 2021' })).toBeInTheDocument()
      expect(view.getAllByRole('columnheader')[0]).toHaveTextContent('Su')
    })

    it('picks today with the button and closes', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))
      await view.events.click(view.getByRole('button', { name: 'Open the months overlay' }))
      await view.events.click(view.getByRole('button', { name: 'Today' }))

      expect(emittedValues(view)).toEqual(['2021-04-13'])
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      expect(view.getByLabelText('Date')).toHaveFocus()
    })

    it('picks today with the button and continues to the time panel', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))
      await view.events.click(view.getByRole('button', { name: 'Today' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T08:00:00Z'])
      expect(view.getByLabelText('Hours')).toBeInTheDocument()
      expect(view.queryByRole('button', { name: 'Today' })).not.toBeInTheDocument()
    })

    it('disables the today button when today is out of bounds', async () => {
      const view = await renderDateField({ minDate: '2021-04-14' })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.getByRole('button', { name: 'Today' })).toBeDisabled()
    })

    it('shows the calendar weeks when the setting asks for them', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.queryByRole('columnheader', { name: 'Calendar week' })).not.toBeInTheDocument()

      await view.events.keyboard('{Escape}')

      mockApplicationConfig({ datepicker_show_calendar_weeks: true })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.getByRole('columnheader', { name: 'Calendar week' })).toBeInTheDocument()

      const weeks = Array.from(
        view.container.ownerDocument.querySelectorAll('[data-test-id="field-date-week"]'),
      ).map((week) => week.textContent?.trim())

      expect(weeks).toEqual(['13', '14', '15', '16', '17'])
      expect(view.getAllByRole('rowheader')[0]).toHaveClass('cursor-default', 'font-bold')
    })

    it('shows the panel alongside the clicked group on a click on the groups', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date') as HTMLInputElement

      await view.events.pointer({ target: input, offset: 9, keys: '[MouseLeft]' })
      await waitForNextTick()

      expect(view.getByRole('dialog', { name: 'Choose date' })).not.toHaveAttribute('aria-modal')
      expect(input).toHaveFocus()
      expect([input.selectionStart, input.selectionEnd]).toEqual([8, 10])

      await view.events.keyboard('15')

      expect(emittedValues(view)).toEqual(['2021-04-15'])
      expect(
        view.container.ownerDocument.querySelector('td[aria-selected="true"]'),
      ).toHaveTextContent('15')
    })

    it('shows the time panel alongside a clicked time group', async () => {
      const view = await renderDateField({
        type: 'datetime',
        value: '2021-04-12T09:30:00Z',
      })

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 15, keys: '[MouseLeft]' })
      await waitForNextTick()

      expect(view.getByLabelText('Hours')).toBeInTheDocument()
      expect(input).toHaveFocus()
    })

    it('starts at the first group with the panel alongside on a click behind the groups', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date') as HTMLInputElement

      mockGroupsWidth(view)

      await clickInputAt(input, 200)

      expect(view.getByRole('dialog', { name: 'Choose date' })).toBeInTheDocument()
      expect(input).toHaveFocus()
      expect([input.selectionStart, input.selectionEnd]).toEqual([0, 4])

      await view.events.keyboard('20210412')

      expect(emittedValues(view)).toEqual(['2021-04-12'])
      expect(
        view.container.ownerDocument.querySelector('td[aria-selected="true"]'),
      ).toHaveTextContent('12')

      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view).at(-1)).toBe('2021-04-15')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      expect(input).toHaveFocus()
    })

    it('follows the edited group between the calendar and the time panel', async () => {
      const view = await renderDateField({
        type: 'datetime',
        value: '2021-04-12T09:30:00Z',
      })

      const input = view.getByLabelText('Date') as HTMLInputElement

      mockGroupsWidth(view)

      await clickInputAt(input, 200)

      expect(view.getByRole('grid', { name: 'April 2021' })).toBeInTheDocument()

      await view.events.keyboard('{End}')

      expect(view.getByLabelText('Hours')).toBeInTheDocument()
      expect(input).toHaveFocus()

      await view.events.keyboard('{Home}')

      expect(view.getByRole('grid', { name: 'April 2021' })).toBeInTheDocument()
      expect(input).toHaveFocus()
    })

    it('closes the panel shown alongside once the focus leaves the field', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await view.events.pointer({ target: input, offset: 0, keys: '[MouseLeft]' })
      await waitForNextTick()

      expect(view.getByRole('dialog')).toBeInTheDocument()

      await view.events.tab()
      await view.events.tab()
      await view.events.tab()

      expect(view.getByRole('button', { name: 'Choose date' })).toHaveFocus()
      expect(view.getByRole('dialog')).toBeInTheDocument()

      const outside = document.createElement('button')
      document.body.append(outside)
      outside.focus()
      await waitForNextTick()

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()

      outside.remove()
    })

    it('keeps a single cell of each grid in the tab order', async () => {
      const view = await renderDateField()

      await openPanel(view)

      const tabStops = () =>
        view.getByRole('dialog').querySelectorAll('[role="grid"] button[tabindex="0"]')

      expect(tabStops()).toHaveLength(1)
      expect(tabStops()[0]).toHaveAccessibleName('Tuesday, April 13th, 2021')

      await view.events.click(view.getByRole('button', { name: 'Open the months overlay' }))

      expect(tabStops()).toHaveLength(1)
      expect(tabStops()[0]).toHaveAccessibleName('April 2021')

      await view.events.click(view.getByRole('button', { name: 'Open the years overlay' }))

      expect(tabStops()).toHaveLength(1)
      expect(tabStops()[0]).toHaveTextContent('2021')
    })

    it('is modal only when it takes the focus', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date') as HTMLInputElement

      await openPanel(view)

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')

      await view.events.keyboard('{Escape}')

      await view.events.click(input)
      await waitForNextTick()

      expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')
      expect(input).toHaveFocus()
    })

    it('hands the focus back to the input on a click into it', async () => {
      const view = await renderDateField()

      const input = view.getByLabelText('Date')

      await openPanel(view)
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')

      await view.events.click(input)
      await waitForNextTick()

      expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')
      expect(input).toHaveFocus()
    })

    it('moves the focus into the panel on a click on the label', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByText('Date'))
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')
    })

    it.each([
      {
        control: 'label',
        find: (view: Awaited<ReturnType<typeof renderDateField>>) => view.getByText('Date'),
      },
      {
        control: 'button',
        find: (view: Awaited<ReturnType<typeof renderDateField>>) =>
          view.getByRole('button', { name: 'Choose date' }),
      },
    ])(
      'moves the focus into the panel shown alongside on a click on the $control',
      async ({ find }) => {
        const view = await renderDateField()

        await view.events.click(view.getByLabelText('Date'))
        await waitForNextTick()

        expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')

        await view.events.click(find(view))
        await waitForNextTick()

        expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
        expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')
      },
    )

    it('keeps a stretch selected by hand while the panel holds the focus', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date') as HTMLInputElement

      await openPanel(view)
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')

      await view.events.pointer([
        { target: input, offset: 0, keys: '[MouseLeft>]' },
        { offset: 10 },
        { keys: '[/MouseLeft]' },
      ])
      await waitForNextTick()

      expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')
      expect(input).toHaveFocus()
      expect([input.selectionStart, input.selectionEnd]).toEqual([0, 10])
    })

    it('recognizes a click on the label after a stretch was selected by hand', async () => {
      const view = await renderDateField({ value: '2021-04-12' })

      const input = view.getByLabelText('Date')

      await view.events.pointer([
        { target: input, offset: 0, keys: '[MouseLeft>]' },
        { offset: 10 },
        { keys: '[/MouseLeft]' },
      ])

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()

      // The click a label passes on, where the input kept the focus in between.
      await fireEvent.click(input)
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
    })

    it('stays closed when the field is focused with the keyboard', async () => {
      const view = await renderDateField()

      await view.events.tab()

      expect(view.getByLabelText('Date')).toHaveFocus()
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it.each(['{Enter}', ' '])(
      'moves the focus into the panel shown alongside with the key "%s"',
      async (key) => {
        const view = await renderDateField()

        await view.events.click(view.getByLabelText('Date'))
        await waitForNextTick()

        expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')

        await view.events.keyboard(key)
        await waitForNextTick()

        expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
        expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')
      },
    )

    it('opens with the space key on a group', async () => {
      const view = await renderDateField()

      await view.events.tab()
      await view.events.keyboard(' ')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')
    })

    it('takes a space behind a typed character for the separator of the format', async () => {
      const view = await renderDateField({ type: 'datetime' })

      const input = view.getByLabelText('Date')

      await view.events.tab()
      await view.events.keyboard('2021-04-12 09:30')

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      expect(input).toHaveDisplayValue('2021-04-12 09:30')

      await view.events.keyboard('  ')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toBeInTheDocument()
    })

    it.each([
      {
        type: 'date',
        format: ['FORMAT_DATE', 'yyyy. mm. dd.'],
        typed: '2021. 04. 12.',
        shown: '2021. 04. 12.',
      },
      {
        type: 'datetime',
        format: ['FORMAT_DATETIME', 'd.m.yyyy. HH:MM'],
        typed: '12.4.2021. 09:30',
        shown: '12.04.2021. 09:30',
      },
      {
        type: 'datetime',
        format: ['FORMAT_DATETIME', 'dd.mm.yyyy, HH:MM'],
        typed: '12.04.2021, 09:30',
        shown: '12.04.2021, 09:30',
      },
    ])(
      'takes a space behind a typed mark for the separator "$format.1"',
      async ({ type, format, typed, shown }) => {
        i18n.setTranslationMap(new Map([format as [string, string]]))

        const view = await renderDateField({ type })

        await view.events.tab()
        await view.events.keyboard(typed)
        await waitForNextTick()

        expect(view.queryByRole('dialog')).not.toBeInTheDocument()
        expect(view.getByLabelText('Date')).toHaveDisplayValue(shown)
      },
    )

    it('opens with the space key once the typed group was left', async () => {
      const view = await renderDateField()

      await view.events.tab()
      await view.events.keyboard('2021{ArrowLeft} ')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toBeInTheDocument()
    })

    it('takes a space behind a typed half of the day for the separator of the format', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({
        type: 'datetime',
        value: '2021-04-12T09:30:00Z',
      })

      await view.events.tab()
      await view.events.keyboard('{End}p ')
      await waitForNextTick()

      expect(view.getByLabelText('Date')).toHaveDisplayValue('04/12/2021 09:30 pm')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('moves the focus onto the day the input settles on, with a time still missing', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await view.events.tab()
      await view.events.keyboard('20210512{Enter}')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
      expect(document.activeElement).toHaveAccessibleName('Wednesday, May 12th, 2021')
    })

    it('moves the focus onto the day the input settles on, from the panel shown alongside', async () => {
      const view = await renderDateField()

      await view.events.pointer({
        target: view.getByLabelText('Date'),
        offset: 0,
        keys: '[MouseLeft]',
      })
      await waitForNextTick()

      expect(view.getByRole('dialog')).not.toHaveAttribute('aria-modal')

      await view.events.keyboard('2021051{Enter}')
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
      expect(document.activeElement).toHaveAccessibleName('Saturday, May 1st, 2021')
    })

    it('opens on a click into the box beside the icons', async () => {
      const view = await renderDateField()

      await view.events.click(view.getByTestId('field-date'))
      await waitForNextTick()

      expect(view.getByRole('dialog')).toHaveAttribute('aria-modal', 'true')
    })

    it('does not open while disabled', async () => {
      const view = await renderDateField({ disabled: true })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))
      await view.events.click(view.getByTestId('field-date'))

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })
  })

  describe('bounds', () => {
    it('disables days after today, if pastOnly present', async () => {
      const view = await renderDateField({ pastOnly: true })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      const tomorrow = view.getByRole('button', { name: 'Wednesday, April 14th, 2021' })

      expect(tomorrow).toHaveAttribute('aria-disabled', 'true')
      expect(tomorrow).toHaveAttribute('tabindex', '-1')
      expect(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' })).toHaveAttribute(
        'tabindex',
        '0',
      )

      await view.events.click(tomorrow)

      expect(emittedValues(view)).toBeUndefined()
      expect(view.getByRole('dialog')).toBeInTheDocument()

      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13'])
    })

    it('keeps the keyboard cursor off disabled days', async () => {
      const view = await renderDateField({ pastOnly: true })

      await view.events.click(view.getByLabelText('Date'))
      await view.events.keyboard('{Alt>}{ArrowDown}{/Alt}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')

      await view.events.keyboard('{ArrowRight}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')

      await view.events.keyboard('{ArrowLeft}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Monday, April 12th, 2021')
    })

    it('disables days refused by the callback', async () => {
      const view = await renderDateField({
        disabledDays: (date: Date) => date.getDate() === 15,
      })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))

      expect(view.getByRole('button', { name: 'Thursday, April 15th, 2021' })).toHaveAttribute(
        'aria-disabled',
        'true',
      )
      expect(view.getByRole('button', { name: 'Friday, April 16th, 2021' })).not.toHaveAttribute(
        'aria-disabled',
      )
    })
  })

  describe('time panel', () => {
    const selection = (element: HTMLElement) => {
      const input = element as HTMLInputElement

      return [input.selectionStart, input.selectionEnd]
    }

    const pickDay = async (view: Awaited<ReturnType<typeof renderDateField>>) => {
      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))
      await waitForNextTick()
    }

    it('defaults a picked date to the morning and replaces the time by typing', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)

      expect(emittedValues(view)).toEqual(['2021-04-15T08:00:00Z'])

      const hours = view.getByLabelText('Hours')
      const minutes = view.getByLabelText('Minutes')

      expect(hours).toHaveDisplayValue('08')
      expect(minutes).toHaveDisplayValue('00')
      expect(hours).toHaveFocus()
      expect(selection(hours)).toEqual([0, 2])

      await view.events.keyboard('14')
      await waitForNextTick()

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T14:00:00Z')
      expect(hours).toHaveDisplayValue('14')
      expect(minutes).toHaveFocus()
      expect(selection(minutes)).toEqual([0, 2])

      await view.events.keyboard('30')
      await waitForNextTick()

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T14:30:00Z')
      expect(minutes).toHaveDisplayValue('30')
      expect(minutes).toHaveFocus()
      expect(selection(minutes)).toEqual([0, 2])

      await view.events.keyboard('{Enter}')

      expect(view.getByLabelText('Date')).toHaveDisplayValue('2021-04-15 14:30')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('focuses the hours with the value selected after picking today', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Today' }))
      await waitForNextTick()

      const hours = view.getByLabelText('Hours')

      expect(hours).toHaveFocus()
      expect(selection(hours)).toEqual([0, 2])
    })

    it('completes a single digit and starts over on a digit beyond the range', async () => {
      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T15:30:00Z' })

      await pickDay(view)

      const hours = view.getByLabelText('Hours')
      const minutes = view.getByLabelText('Minutes')

      await view.events.keyboard('9')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('09')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T09:30:00Z')
      expect(minutes).toHaveFocus()

      await view.events.keyboard('{ArrowLeft}')
      await waitForNextTick()

      expect(hours).toHaveFocus()
      expect(selection(hours)).toEqual([0, 2])

      await view.events.keyboard('2')

      expect(hours).toHaveDisplayValue('02')
      expect(hours).toHaveFocus()

      await view.events.keyboard('5')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('05')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T05:30:00Z')
      expect(minutes).toHaveFocus()
    })

    it('completes a pending digit on a typed separator', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)
      await view.events.keyboard('1:30')
      await waitForNextTick()

      expect(view.getByLabelText('Hours')).toHaveDisplayValue('01')
      expect(view.getByLabelText('Minutes')).toHaveDisplayValue('30')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T01:30:00Z')
    })

    it('completes a pending digit when the field is clicked again', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)

      const hours = view.getByLabelText('Hours')

      await view.events.keyboard('1')
      await view.events.click(hours)
      await waitForNextTick()

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T01:00:00Z')
      expect(hours).toHaveFocus()
      expect(selection(hours)).toEqual([0, 2])

      await view.events.keyboard('5')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('05')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T05:00:00Z')
    })

    it('takes pasted text as if typed and drops what follows a complete value', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)
      await view.events.paste('14:30')
      await waitForNextTick()

      expect(view.getByLabelText('Hours')).toHaveDisplayValue('14')
      expect(view.getByLabelText('Minutes')).toHaveDisplayValue('00')
      expect(view.getByLabelText('Minutes')).toHaveFocus()
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T14:00:00Z')
    })

    it('steps with the arrow keys, wraps at the bounds and keeps the value selected', async () => {
      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T23:59:00Z' })

      await pickDay(view)

      const hours = view.getByLabelText('Hours')
      const minutes = view.getByLabelText('Minutes')

      await view.events.keyboard('{ArrowUp}')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('00')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T00:59:00Z')
      expect(selection(hours)).toEqual([0, 2])

      await view.events.keyboard('{ArrowRight}')
      await waitForNextTick()

      expect(minutes).toHaveFocus()
      expect(selection(minutes)).toEqual([0, 2])

      await view.events.keyboard('{ArrowUp}')
      await waitForNextTick()

      expect(minutes).toHaveDisplayValue('00')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T00:00:00Z')

      await view.events.keyboard('{ArrowDown}')
      await waitForNextTick()

      expect(minutes).toHaveDisplayValue('59')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T00:59:00Z')
      expect(selection(minutes)).toEqual([0, 2])
    })

    it('selects the value when a field is clicked', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)

      const minutes = view.getByLabelText('Minutes')

      await view.events.click(minutes)

      expect(minutes).toHaveFocus()
      expect(selection(minutes)).toEqual([0, 2])

      // A browser would collapse the selection after a press into it; jsdom never does.
      expect(
        minutes.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true })),
      ).toBe(false)

      await view.events.click(minutes)

      expect(minutes).toHaveFocus()
      expect(selection(minutes)).toEqual([0, 2])
    })

    it('keeps a time moved by the bounds selected, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))
      await waitForNextTick()

      const hours = view.getByLabelText('Hours')

      expect(emittedValues(view)).toEqual(['2021-04-13T11:10:00Z'])

      await view.events.keyboard('{ArrowDown}')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('11')
      expect(selection(hours)).toEqual([0, 2])
      expect(emittedValues(view).at(-1)).toBe('2021-04-13T11:10:00Z')
    })

    it('applies a half-typed value on enter', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)
      await view.events.keyboard('1{Enter}')

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T01:00:00Z')
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('exposes the value shown as the value of the spinbutton', async () => {
      const view = await renderDateField({ type: 'datetime' })

      await pickDay(view)

      const hours = view.getByRole('spinbutton', { name: 'Hours' })

      expect(hours).toHaveAttribute('aria-valuenow', '8')

      await view.events.keyboard('1')

      expect(hours).toHaveDisplayValue('01')
      expect(hours).toHaveAttribute('aria-valuenow', '1')

      await view.events.keyboard('{Backspace}')

      expect(hours).toHaveDisplayValue('')
      expect(hours).not.toHaveAttribute('aria-valuenow')
    })

    it('restores an emptied value once the field is left', async () => {
      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T15:30:00Z' })

      await pickDay(view)

      const hours = view.getByLabelText('Hours')

      await view.events.keyboard('{Backspace}')

      expect(hours).toHaveDisplayValue('')

      await view.events.tab()

      expect(hours).toHaveDisplayValue('15')
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T15:30:00Z')
    })

    it('keeps the half of the day and refuses a zero hour on a 12-hour clock', async () => {
      i18n.setTranslationMap(new Map([['FORMAT_DATETIME', 'mm/dd/yyyy l:MM P']]))

      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T15:30:00Z' })

      await view.events.click(
        view.getByRole('button', { name: 'Change date, 04/10/2021 03:30 pm' }),
      )
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))
      await waitForNextTick()

      const hours = view.getByLabelText('Hours')

      await view.events.keyboard('00')
      await waitForNextTick()

      expect(hours).toHaveDisplayValue('03')
      expect(hours).toHaveFocus()
      expect(selection(hours)).toEqual([0, 2])
      expect(emittedValues(view).at(-1)).toBe('2021-04-15T15:30:00Z')

      await view.events.keyboard('12')
      await view.events.click(view.getByRole('button', { name: 'Done' }))

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T12:30:00Z')
      expect(view.getByLabelText('Date')).toHaveDisplayValue('04/15/2021 12:30 pm')
    })

    it('falls back to the current time when the morning is already past, if futureOnly present', async () => {
      const view = await renderDateField({ type: 'datetime', futureOnly: true })

      await view.events.click(view.getByRole('button', { name: 'Choose date' }))
      await view.events.click(view.getByRole('button', { name: 'Tuesday, April 13th, 2021' }))

      expect(emittedValues(view)).toEqual(['2021-04-13T11:10:00Z'])
    })

    it('keeps the time of the current value when picking another day', async () => {
      const view = await renderDateField({
        type: 'datetime',
        value: '2021-04-10T15:30:00Z',
      })

      await view.events.click(view.getByRole('button', { name: 'Change date, 2021-04-10 15:30' }))
      await view.events.click(view.getByRole('button', { name: 'Thursday, April 15th, 2021' }))

      expect(emittedValues(view).at(-1)).toBe('2021-04-15T15:30:00Z')
    })
  })

  describe('right-to-left language', () => {
    beforeEach(() => {
      initializePiniaStore()
      useLocaleStore().localeData = { dir: EnumTextDirection.Rtl } as any
    })

    afterEach(() => {
      useLocaleStore().localeData = null
    })

    const iconOf = (button: HTMLElement) => button.querySelector('use')?.getAttribute('href')

    it('keeps the value in the order of its format', async () => {
      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T15:30:00Z' })

      const input = view.getByLabelText('Date')

      expect(input).toHaveAttribute('dir', 'ltr')
      expect(input).toHaveDisplayValue('2021-04-10 15:30')
    })

    it('points the header buttons outwards', async () => {
      const view = await renderDateField()

      await openPanel(view)

      expect(iconOf(view.getByRole('button', { name: 'Previous month' }))).toBe(
        '#icon-chevron-right',
      )
      expect(iconOf(view.getByRole('button', { name: 'Next month' }))).toBe('#icon-chevron-left')

      await view.events.click(view.getByRole('button', { name: 'Open the months overlay' }))

      expect(iconOf(view.getByRole('button', { name: 'Previous year' }))).toBe(
        '#icon-chevron-right',
      )
      expect(iconOf(view.getByRole('button', { name: 'Next year' }))).toBe('#icon-chevron-left')
    })

    it('moves the focus to the cell on the side of the arrow key', async () => {
      const view = await renderDateField()

      await openPanel(view)
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Tuesday, April 13th, 2021')

      await view.events.keyboard('{ArrowRight}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Monday, April 12th, 2021')

      await view.events.keyboard('{ArrowLeft}{ArrowLeft}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('Wednesday, April 14th, 2021')

      await view.events.click(view.getByRole('button', { name: 'Open the months overlay' }))
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('April 2021')

      await view.events.keyboard('{ArrowLeft}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('May 2021')

      await view.events.keyboard('{ArrowRight}{ArrowRight}')
      await waitForNextTick()

      expect(document.activeElement).toHaveAccessibleName('March 2021')
    })

    it('reads the time panel from left to right', async () => {
      const view = await renderDateField({ type: 'datetime', value: '2021-04-10T15:30:00Z' })

      await openPanel(view)
      await view.events.click(view.getByRole('button', { name: 'Saturday, April 10th, 2021' }))
      await waitForNextTick()

      const hours = view.getByLabelText('Hours')

      expect(hours.parentElement).toHaveAttribute('dir', 'ltr')
      expect(hours).toHaveFocus()

      await view.events.keyboard('{ArrowRight}')

      expect(view.getByLabelText('Minutes')).toHaveFocus()
    })
  })
})
