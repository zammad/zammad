// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'

import { useAutoCompleteChildPage } from '../useAutoCompleteChildPage.ts'

import type { LoadedChildOptions } from '../types.ts'

const parentOption: AutoCompleteOption = { value: 1, label: 'Parent', hasChildren: true }
const otherParentOption: AutoCompleteOption = { value: 2, label: 'Other', hasChildren: true }

const childOption = (value: number): AutoCompleteOption => ({ value, label: `Child ${value}` })

const deferredPage = () => {
  let resolve!: (page?: LoadedChildOptions) => void

  const promise = new Promise<LoadedChildOptions | undefined>((resolvePromise) => {
    resolve = resolvePromise
  })

  return { promise, resolve }
}

beforeEach(() => {
  useNotifications().clearAllNotifications()
})

describe('useAutoCompleteChildPage', () => {
  it('loads the first options on open and further ones after them', async () => {
    const loadPage = vi
      .fn()
      .mockResolvedValueOnce({ options: [childOption(1)], nextCursor: 'MQ' })
      .mockResolvedValueOnce({ options: [childOption(1), childOption(2)] })

    const childPage = useAutoCompleteChildPage(loadPage)

    expect(childPage.isOpen.value).toBe(false)

    const opening = childPage.open(parentOption)

    expect(childPage.isOpen.value).toBe(true)
    expect(childPage.isLoading.value).toBe(true)

    await opening

    expect(loadPage).toHaveBeenLastCalledWith(parentOption)
    expect(childPage.isLoading.value).toBe(false)
    expect(childPage.options.value).toEqual([childOption(1)])
    expect(childPage.hasMore.value).toBe(true)

    await childPage.loadMore()

    expect(loadPage).toHaveBeenLastCalledWith(parentOption, 'MQ')
    expect(childPage.options.value).toEqual([childOption(1), childOption(2)])
    expect(childPage.hasMore.value).toBe(false)

    await childPage.loadMore()

    expect(loadPage).toHaveBeenCalledTimes(2)
  })

  it('drops a page which arrives after another parent was opened', async () => {
    const firstPage = deferredPage()

    const loadPage = vi
      .fn()
      .mockReturnValueOnce(firstPage.promise)
      .mockResolvedValueOnce({ options: [childOption(2)] })

    const childPage = useAutoCompleteChildPage(loadPage)

    const opening = childPage.open(parentOption)

    await childPage.open(otherParentOption)

    firstPage.resolve({ options: [childOption(1)], nextCursor: 'MQ' })
    await opening

    expect(childPage.options.value).toEqual([childOption(2)])
    expect(childPage.hasMore.value).toBe(false)
  })

  it('waits for the options already on the way when the same parent is opened again', async () => {
    const firstOptions = deferredPage()

    const loadPage = vi.fn().mockReturnValueOnce(firstOptions.promise)

    const childPage = useAutoCompleteChildPage(loadPage)

    const opening = childPage.open(parentOption)

    childPage.close()

    const reopening = childPage.open(parentOption)

    firstOptions.resolve({ options: [childOption(1)], nextCursor: 'MQ' })
    await Promise.all([opening, reopening])

    expect(loadPage).toHaveBeenCalledTimes(1)
    expect(childPage.isLoading.value).toBe(false)
    expect(childPage.options.value).toEqual([childOption(1)])
    expect(useNotifications().notifications.value).toHaveLength(0)
  })

  it('drops a further page which arrives after the page was closed', async () => {
    const nextPage = deferredPage()

    const loadPage = vi
      .fn()
      .mockResolvedValueOnce({ options: [childOption(1)], nextCursor: 'MQ' })
      .mockReturnValueOnce(nextPage.promise)

    const childPage = useAutoCompleteChildPage(loadPage)

    await childPage.open(parentOption)

    const loadingMore = childPage.loadMore()

    expect(childPage.isLoadingMore.value).toBe(true)

    childPage.close()

    nextPage.resolve({ options: [childOption(2)] })
    await loadingMore

    expect(childPage.isOpen.value).toBe(false)
    expect(childPage.isLoadingMore.value).toBe(false)
    expect(childPage.options.value).toEqual([])
  })

  it('closes again and notifies when the first page cannot be loaded', async () => {
    const childPage = useAutoCompleteChildPage(vi.fn().mockResolvedValue(undefined))

    await childPage.open(parentOption)

    expect(childPage.isOpen.value).toBe(false)
    expect(childPage.isLoading.value).toBe(false)
    expect(useNotifications().notifications.value).toHaveLength(1)
  })

  it('keeps the options and asks for the same page again after a further page failed', async () => {
    const loadPage = vi
      .fn()
      .mockResolvedValueOnce({ options: [childOption(1)], nextCursor: 'MQ' })
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce({ options: [childOption(1), childOption(2)] })

    const childPage = useAutoCompleteChildPage(loadPage)

    await childPage.open(parentOption)
    await childPage.loadMore()

    expect(childPage.isLoadingMore.value).toBe(false)
    expect(childPage.options.value).toEqual([childOption(1)])
    expect(childPage.hasMore.value).toBe(true)
    expect(useNotifications().notifications.value).toHaveLength(1)

    await childPage.loadMore()

    expect(loadPage).toHaveBeenLastCalledWith(parentOption, 'MQ')
    expect(childPage.options.value).toEqual([childOption(1), childOption(2)])
  })

  it('shows known options at once and replaces them with the refreshed ones', async () => {
    const refresh = deferredPage()

    const loadPage = vi
      .fn()
      .mockResolvedValueOnce({
        options: [childOption(1)],
        nextCursor: 'MQ',
        refresh: refresh.promise,
      })
      .mockResolvedValueOnce({ options: [childOption(1), childOption(2), childOption(3)] })

    const childPage = useAutoCompleteChildPage(loadPage)

    await childPage.open(parentOption)

    expect(childPage.isLoading.value).toBe(false)
    expect(childPage.options.value).toEqual([childOption(1)])

    // Further options wait for the refresh and continue from its cursor.
    const loadingMore = childPage.loadMore()

    expect(childPage.isLoadingMore.value).toBe(true)
    expect(loadPage).toHaveBeenCalledTimes(1)

    refresh.resolve({ options: [childOption(1), childOption(2)], nextCursor: 'Mg' })
    await loadingMore

    expect(loadPage).toHaveBeenLastCalledWith(parentOption, 'Mg')
    expect(childPage.options.value).toEqual([childOption(1), childOption(2), childOption(3)])
    expect(childPage.isLoadingMore.value).toBe(false)
  })

  it('asks for no further options when the refresh brought all of them', async () => {
    const loadPage = vi.fn().mockResolvedValueOnce({
      options: [childOption(1)],
      nextCursor: 'MQ',
      refresh: Promise.resolve({ options: [childOption(1), childOption(2)] }),
    })

    const childPage = useAutoCompleteChildPage(loadPage)

    await childPage.open(parentOption)
    await childPage.loadMore()

    expect(loadPage).toHaveBeenCalledTimes(1)
    expect(childPage.options.value).toEqual([childOption(1), childOption(2)])
    expect(childPage.hasMore.value).toBe(false)
    expect(childPage.isLoadingMore.value).toBe(false)
  })

  it('drops a refresh which arrives after the page was left and keeps the options on a failed one', async () => {
    const lateRefresh = deferredPage()

    const loadPage = vi
      .fn()
      .mockResolvedValueOnce({ options: [childOption(1)], refresh: lateRefresh.promise })
      .mockResolvedValueOnce({ options: [childOption(2)], refresh: Promise.resolve(undefined) })

    const childPage = useAutoCompleteChildPage(loadPage)

    await childPage.open(parentOption)
    await childPage.open(otherParentOption)

    lateRefresh.resolve({ options: [childOption(9)] })
    await lateRefresh.promise
    await Promise.resolve()

    expect(childPage.options.value).toEqual([childOption(2)])
    expect(useNotifications().notifications.value).toHaveLength(0)
  })
})
