// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useEventListener, useInfiniteScroll } from '@vueuse/core'
import { computed, nextTick, ref, watch, type Ref } from 'vue'

import { useDebouncedLoading } from '#shared/composables/useDebouncedLoading.ts'

interface SelectLoadMoreOptions {
  optionCount: () => number
  hasMore: () => boolean
  isLoadingMore: () => boolean
  loadMore: () => (() => Promise<void>) | undefined
}

const LOAD_MORE_DISTANCE = 100

export const useSelectLoadMore = (
  listboxElement: Readonly<Ref<HTMLElement | null>>,
  { optionCount, hasMore, isLoadingMore, loadMore }: SelectLoadMoreOptions,
) => {
  // A load which brings no further options (it failed, for example) is not repeated on its own,
  //   otherwise it would run again and again for as long as the end of the list is in view.
  const isLoadMorePaused = ref(false)

  const getOptionElements = () =>
    Array.from<HTMLElement>(listboxElement.value?.querySelectorAll('[role="option"]') || [])

  const loadMoreOptions = async () => {
    const onLoadMore = loadMore()

    if (!onLoadMore || isLoadingMore()) return

    // The first options replace the loader in a transition, and until then the list is short
    //   enough to count as scrolled to its end.
    if (!getOptionElements().length) return

    const previousOptionCount = optionCount()

    await onLoadMore()
    await nextTick()

    isLoadMorePaused.value = optionCount() === previousOptionCount
  }

  useInfiniteScroll(listboxElement, loadMoreOptions, {
    distance: LOAD_MORE_DISTANCE,
    canLoadMore: () => hasMore() && !isLoadingMore() && !isLoadMorePaused.value,
    eventListenerOptions: {
      passive: true,
    },
  })

  useEventListener(
    listboxElement,
    'scroll',
    () => {
      const listbox = listboxElement.value

      if (!isLoadMorePaused.value || !listbox) return

      const scrollRange = listbox.scrollHeight - listbox.clientHeight
      const distanceToEnd = scrollRange - listbox.scrollTop

      // A list which cannot scroll further away from its end than the load distance resumes at its top.
      if (distanceToEnd > Math.min(LOAD_MORE_DISTANCE, scrollRange - 1))
        isLoadMorePaused.value = false
    },
    { passive: true },
  )

  watch(hasMore, () => {
    isLoadMorePaused.value = false
  })

  const isLastOptionFocused = () => {
    const lastOptionElement = getOptionElements().at(-1)

    return Boolean(lastOptionElement) && lastOptionElement === document.activeElement
  }

  // Wrapping around from the last option would hide that more options are to come.
  const continueAfterLastOption = () => {
    if (!hasMore() || !isLastOptionFocused()) return true

    loadMoreOptions()

    return false
  }

  const { debouncedLoading: showsLoadingMore } = useDebouncedLoading({
    isLoading: computed(() => isLoadingMore() && optionCount() > 0),
    ms: 150,
  })

  return {
    showsLoadingMore,
    continueAfterLastOption,
  }
}
