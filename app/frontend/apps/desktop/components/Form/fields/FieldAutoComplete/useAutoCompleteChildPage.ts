// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed, markRaw, ref, shallowRef } from 'vue'

import {
  NotificationTypes,
  useNotifications,
} from '#shared/components/CommonNotifications/index.ts'
import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'

import type { AutoCompleteChildPage, ChildOptionsLoader, LoadedChildOptions } from './types.ts'

export const useAutoCompleteChildPage = (loadPage: ChildOptionsLoader): AutoCompleteChildPage => {
  const parentOption = shallowRef<AutoCompleteOption>()
  const options = ref<AutoCompleteOption[]>([])
  const cursor = ref<string>()
  const isLoading = ref(false)
  const isLoadingMore = ref(false)

  // Opening and closing start a new visit, a page which arrives for an earlier one is dropped.
  let currentVisit = 0

  // Opening the same parent again while its options are on the way waits for that request,
  //   asking a second time would only abort it.
  let pendingOpen:
    | { value: AutoCompleteOption['value']; options: ReturnType<ChildOptionsLoader> }
    | undefined

  const loadFirstOptions = (newParentOption: AutoCompleteOption) => {
    if (pendingOpen?.value === newParentOption.value) return pendingOpen.options

    const options = loadPage(newParentOption).finally(() => {
      if (pendingOpen?.options === options) pendingOpen = undefined
    })

    pendingOpen = { value: newParentOption.value, options }

    return options
  }

  const { notify } = useNotifications()

  const notifyLoadError = () =>
    notify({
      id: 'autocomplete-child-page-load-error',
      type: NotificationTypes.Error,
      message: __('An error occurred during the operation.'),
    })

  // Further options continue from the cursor of the refreshed ones, so they wait for them.
  let pendingRefresh: Promise<void> | undefined

  const applyPage = (page: Omit<LoadedChildOptions, 'refresh'>) => {
    options.value = page.options
    cursor.value = page.nextCursor
  }

  const refreshOptions = (visit: number, refresh: NonNullable<LoadedChildOptions['refresh']>) => {
    const refreshing = refresh
      .then((freshPage) => {
        // A failed refresh keeps the options which are shown already.
        if (visit !== currentVisit || !freshPage) return

        applyPage(freshPage)
      })
      .finally(() => {
        if (pendingRefresh === refreshing) pendingRefresh = undefined
      })

    pendingRefresh = refreshing
  }

  const reset = (newParentOption?: AutoCompleteOption) => {
    currentVisit += 1
    pendingRefresh = undefined
    parentOption.value = newParentOption
    options.value = []
    cursor.value = undefined
    isLoading.value = Boolean(newParentOption)
    isLoadingMore.value = false
  }

  const close = () => reset()

  const open = async (newParentOption: AutoCompleteOption) => {
    reset(newParentOption)

    const visit = currentVisit
    const page = await loadFirstOptions(newParentOption)

    if (visit !== currentVisit) return

    if (!page) {
      notifyLoadError()
      close()
      return
    }

    applyPage(page)
    isLoading.value = false

    if (page.refresh) refreshOptions(visit, page.refresh)
  }

  const loadMore = async () => {
    if (!parentOption.value || !cursor.value || isLoadingMore.value) return

    const visit = currentVisit
    isLoadingMore.value = true

    await pendingRefresh

    if (visit !== currentVisit) return

    // The refresh may have brought all options already.
    if (!parentOption.value || !cursor.value) {
      isLoadingMore.value = false
      return
    }

    const page = await loadPage(parentOption.value, cursor.value)

    if (visit !== currentVisit) return

    isLoadingMore.value = false

    // The cursor stays, so the same page is asked for again on the next attempt.
    if (!page) {
      notifyLoadError()
      return
    }

    applyPage(page)
  }

  // The form field context is reactive and would unwrap the refs.
  return markRaw({
    isOpen: computed(() => Boolean(parentOption.value)),
    options,
    isLoading,
    isLoadingMore,
    hasMore: computed(() => Boolean(cursor.value)),
    open,
    close,
    loadMore,
  })
}
