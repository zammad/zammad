// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { SelectOption, SelectValue } from '#shared/components/CommonSelect/types.ts'
import type { AvatarUser } from '#shared/components/CommonUserAvatar/types.ts'
import type { AutoCompleteProps } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'

export interface SelectionListOption extends SelectOption {
  secondaryLabel?: string
  // The user an entry stands for, shown with an avatar. Results of the user autocomplete search carry
  //   it under this key already; a form updater sending the selected entries has to use it as well.
  user?: AvatarUser
  // Further attributes the add search can match on, see `filterAttributes`.
  [attribute: string]: unknown
}

export interface SelectionListProps {
  // Without `gqlQuery` the candidates to add from. With it, the selected entries the field starts
  //   with, as a form updater sends them together with the initial value.
  options: SelectionListOption[]
  // Candidates come from this autocomplete search instead of `options`.
  gqlQuery?: AutoCompleteProps['gqlQuery']
  additionalQueryParams?: AutoCompleteProps['additionalQueryParams']
  emptyLabel: string
  addLabel: string
  removeLabel: string
  filterAttributes?: string[]
  historicalOptions?: Record<string, string>
  noOptionsLabelTranslation?: boolean
}

export type SelectionListContext = FormFieldContext<SelectionListProps>

export type SelectionListValue = SelectValue[]

export interface SelectionListEntry {
  value: SelectValue
  label: string
  icon?: string
  secondaryLabel?: string
  user?: AvatarUser
}
