// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed, toValue, type MaybeRefOrGetter } from 'vue'

// While picking several options the dropdown stays open, so its closing has to be offered, not
//   only left to a click elsewhere or Escape.
export const useAcceptSelection = (
  multiple: MaybeRefOrGetter<boolean | undefined>,
  value: MaybeRefOrGetter<unknown>,
) => {
  const hasSelection = computed(() => {
    const currentValue = toValue(value)

    return Boolean(toValue(multiple)) && Array.isArray(currentValue) && currentValue.length > 0
  })

  const acceptSelectionAction = {
    label: __('accept selection'),
    icon: 'check2-circle',
  }

  return { hasSelection, acceptSelectionAction }
}
