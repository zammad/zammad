// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'

// Suggestions carry the address of the user record in lowercase, while a selected address keeps
//   its spelling: the local part may be case-sensitive.
export const keepSelectedSpelling = (options: AutoCompleteOption[], selectedValues: unknown) => {
  const selected = new Map(
    [selectedValues]
      .flat()
      .filter((value): value is string => typeof value === 'string')
      .map((value) => [value.toLowerCase(), value]),
  )

  return options.map((option) => {
    const spelling =
      typeof option.value === 'string' ? selected.get(option.value.toLowerCase()) : undefined

    return spelling ? { ...option, value: spelling } : option
  })
}
