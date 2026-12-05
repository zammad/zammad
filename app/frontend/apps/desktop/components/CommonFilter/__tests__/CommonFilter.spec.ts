// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor } from '@testing-library/vue'
import { defineComponent, h, nextTick, ref } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'

import CommonFilter from '../CommonFilter.vue'

// A focusable element after the filter, for the keyboard to move on to.
const renderFilter = (open = false, itemCount = 5) => {
  const searchText = ref('')
  const isOpen = ref(open)
  const count = ref(itemCount)

  const view = renderComponent(
    defineComponent({
      setup: () => () => [
        h(
          CommonFilter,
          {
            label: 'Entry filter',
            itemCount: count.value,
            modelValue: searchText.value,
            'onUpdate:modelValue': (value: string) => {
              searchText.value = value
            },
            open: isOpen.value,
            'onUpdate:open': (value: boolean) => {
              isOpen.value = value
            },
          },
          { default: () => h('span', 'Entries') },
        ),
        h('button', 'Next field'),
      ],
    }),
  )

  return { view, searchText, isOpen, count }
}

describe('CommonFilter', () => {
  it('offers no filter for fewer than five items, but still shows the content beside it', () => {
    const { view } = renderFilter(false, 4)

    expect(view.getByText('Entries')).toBeInTheDocument()
    expect(view.queryByRole('button', { name: 'apply filter' })).not.toBeInTheDocument()
  })

  it('closes and clears once fewer than five items are left', async () => {
    const { view, searchText, isOpen, count } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), 'lead')

    count.value = 4

    await waitFor(() => expect(isOpen.value).toBe(false))
    expect(searchText.value).toBe('')
    expect(view.queryByRole('searchbox', { name: 'Entry filter' })).not.toBeInTheDocument()
  })

  it('shows the content beside the button until the filter is opened', async () => {
    const { view, isOpen } = renderFilter()

    expect(view.getByText('Entries')).toBeInTheDocument()
    expect(view.queryByRole('searchbox')).not.toBeInTheDocument()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))

    expect(isOpen.value).toBe(true)
    expect(view.queryByText('Entries')).not.toBeInTheDocument()
    expect(view.queryByRole('button', { name: 'apply filter' })).not.toBeInTheDocument()
    expect(view.getByRole('searchbox', { name: 'Entry filter' })).toHaveFocus()
  })

  it('hands the trimmed text to its model', async () => {
    const { view, searchText } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), ' lead ')

    expect(searchText.value).toBe('lead')
  })

  it('clears and closes with its clear button', async () => {
    const { view, searchText, isOpen } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), 'lead')
    await view.events.click(view.getByRole('button', { name: 'Clear filter' }))

    expect(searchText.value).toBe('')
    expect(isOpen.value).toBe(false)
    expect(view.getByText('Entries')).toBeInTheDocument()
  })

  it('clears and closes with Escape', async () => {
    const { view, searchText, isOpen } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), 'lead')
    await view.events.keyboard('{Escape}')

    expect(searchText.value).toBe('')
    expect(isOpen.value).toBe(false)
  })

  it('gives the focus back to its button once it closes', async () => {
    const { view } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.keyboard('{Escape}')

    expect(await view.findByRole('button', { name: 'apply filter' })).toHaveFocus()
  })

  it('collapses when the keyboard leaves it empty, and stays open with a filter text', async () => {
    const { view } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), 'lead')

    view.getByRole('button', { name: 'Next field' }).focus()
    await nextTick()

    expect(view.getByRole('searchbox', { name: 'Entry filter' })).toBeInTheDocument()

    await view.events.clear(view.getByRole('searchbox', { name: 'Entry filter' }))

    view.getByRole('button', { name: 'Next field' }).focus()

    expect(await view.findByRole('button', { name: 'apply filter' })).toBeInTheDocument()
    expect(view.queryByRole('searchbox', { name: 'Entry filter' })).not.toBeInTheDocument()
  })

  it('closes on a click outside only while it is empty', async () => {
    const { view, isOpen } = renderFilter()

    await view.events.click(view.getByRole('button', { name: 'apply filter' }))
    await view.events.type(view.getByRole('searchbox', { name: 'Entry filter' }), 'lead')
    await view.events.click(document.body)

    expect(isOpen.value).toBe(true)

    await view.events.clear(view.getByRole('searchbox', { name: 'Entry filter' }))
    await view.events.click(document.body)

    expect(isOpen.value).toBe(false)
  })

  it('opens and closes from outside', async () => {
    const { view, isOpen } = renderFilter(true)

    expect(view.queryByText('Entries')).not.toBeInTheDocument()

    isOpen.value = false

    expect(await view.findByText('Entries')).toBeInTheDocument()
  })
})
