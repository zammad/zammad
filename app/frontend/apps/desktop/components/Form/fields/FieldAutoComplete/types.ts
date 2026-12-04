// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type {
  AutoCompleteOption,
  AutoCompleteProps as DefaultAutoCompleteProps,
} from '#shared/components/Form/fields/FieldAutocomplete/types.ts'

import type { DropdownOptionsAction } from '#desktop/components/CommonSelect/types.ts'

import type { Dictionary } from 'ts-essentials'
import type { Ref } from 'vue'

export interface LoadedChildOptions {
  options: AutoCompleteOption[]
  nextCursor?: string
  // Fresh options to replace these ones, which were known already (e.g. cached).
  refresh?: Promise<Omit<LoadedChildOptions, 'refresh'> | undefined>
}

// Resolves all options loaded so far, the ones before the cursor included, and nothing when
//   they could not be loaded.
export type ChildOptionsLoader = (
  parentOption: AutoCompleteOption,
  cursor?: string,
) => Promise<LoadedChildOptions | undefined>

export interface AutoCompleteChildPage {
  isOpen: Readonly<Ref<boolean>>
  options: Readonly<Ref<AutoCompleteOption[]>>
  isLoading: Readonly<Ref<boolean>>
  isLoadingMore: Readonly<Ref<boolean>>
  hasMore: Readonly<Ref<boolean>>
  open: (parentOption: AutoCompleteOption) => Promise<void>
  close: () => void
  loadMore: () => Promise<void>
}

export interface AutoCompleteProps extends DefaultAutoCompleteProps {
  actions?: DropdownOptionsAction[]
  autoOpenDropdown?: boolean
  stripFilter?: (filter: string) => string
  childPage?: AutoCompleteChildPage
}

export type AutoCompleteOptionValueDictionary = Dictionary<AutoCompleteOption>

export type SelectOptionFunction = (option: AutoCompleteOption, focus?: boolean) => void

export type ClearFilterInputFunction = () => void
