// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/
import { waitFor } from '@testing-library/vue'
import { ref } from 'vue'

import renderComponent, { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import { changeStoredFlag } from '#shared/composables/useKeyboardShortcut/__tests__/support/changeStoredFlag.ts'
import emitter from '#shared/utils/emitter.ts'

import { consumeSearchFieldFocusRequest } from '#desktop/components/Search/searchFieldFocus.ts'

import QuickSearchInput from '../QuickSearchInput.vue'

const renderQuickSearchInput = () => {
  const modelValue = ref('test')
  const searchActive = ref(false)

  const wrapper = renderComponent(QuickSearchInput, {
    vModel: {
      modelValue,
      searchActive,
    },
    router: true,
  })

  return { wrapper, modelValue, searchActive }
}

describe('QuickSearchInput', () => {
  it('models search value', async () => {
    const { wrapper } = renderQuickSearchInput()

    expect(wrapper.getByRole('searchbox')).toHaveValue('test')
  })

  it('shows clear input button when focused', async () => {
    const { wrapper } = renderQuickSearchInput()

    wrapper.getByRole('searchbox', { name: 'Search…' }).focus()

    await waitForNextTick()

    expect(wrapper.getByRole('button', { name: 'Reset search' })).toBeInTheDocument()
  })

  it('emits search active when focused', () => {
    const { wrapper, searchActive } = renderQuickSearchInput()

    expect(searchActive.value).toBe(false)

    wrapper.getByRole('searchbox', { name: 'Search…' }).focus()

    expect(searchActive.value).toBe(true)
  })

  it('emits search active when focused', async () => {
    const { wrapper, searchActive } = renderQuickSearchInput()

    const searchField = wrapper.getByRole('searchbox', { name: 'Search…' })

    searchField.focus()

    expect(searchActive.value).toBe(true)

    await wrapper.events.type(wrapper.baseElement, '{escape}')

    expect(searchActive.value).toBe(false)

    expect(searchField).not.toHaveFocus()
  })

  it('allows clearing and resetting of the search input', async () => {
    const { wrapper, modelValue, searchActive } = renderQuickSearchInput()

    const searchField = wrapper.getByRole('searchbox', { name: 'Search…' })

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Clear search' }))

    expect(modelValue.value).toBe('')
    expect(searchField).toHaveFocus()
    expect(searchActive.value).toBe(true)

    await wrapper.events.click(wrapper.getByRole('button', { name: 'Reset search' }))

    expect(searchActive.value).toBe(false)
  })

  it('redirects to search page on enter', async () => {
    const { wrapper } = renderQuickSearchInput()

    await wrapper.events.type(wrapper.getByRole('searchbox'), 'Example')
    await wrapper.events.keyboard('{enter}')

    const router = getTestRouter()

    await waitFor(() => expect(router.currentRoute.value.name).toBe('Search'))

    expect(router.currentRoute.value.params).toEqual({
      searchTerm: 'testExample',
    })

    // The search is being typed, so the search view takes it over in its own search field.
    expect(consumeSearchFieldFocusRequest()).toBe(true)
  })

  it('asks for the focus again when the search shown is searched once more', async () => {
    const { wrapper, modelValue } = renderQuickSearchInput()

    const router = getTestRouter()

    await router.push({ name: 'Search', params: { searchTerm: 'shown' } })
    consumeSearchFieldFocusRequest()

    modelValue.value = 'shown'
    wrapper.getByRole('searchbox').focus()
    await wrapper.events.keyboard('{enter}')

    await waitFor(() => expect(consumeSearchFieldFocusRequest()).toBe(true))
  })

  it('activates and prefills the search when requested via emitter', async () => {
    const { wrapper, modelValue, searchActive } = renderQuickSearchInput()

    emitter.emit('set-quick-search-field', 'preferences.idoit.object_ids:26')

    await waitForNextTick()

    expect(modelValue.value).toBe('preferences.idoit.object_ids:26')
    expect(searchActive.value).toBe(true)
    expect(wrapper.getByRole('searchbox', { name: 'Search…' })).toHaveFocus()
  })

  it('names the search shortcut on the field without a tooltip', async () => {
    await changeStoredFlag(null)

    const { wrapper } = renderQuickSearchInput()

    const field = wrapper.getByRole('searchbox', { name: 'Search…' })

    expect(field).toHaveAttribute('aria-keyshortcuts', 'S')
    expect(field).not.toHaveAttribute('data-tooltip')

    await changeStoredFlag('false')

    expect(field).not.toHaveAttribute('aria-keyshortcuts')

    await changeStoredFlag(null)
  })
})
