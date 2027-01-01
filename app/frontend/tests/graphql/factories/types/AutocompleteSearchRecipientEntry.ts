// Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

import type { AutocompleteSearchRecipientEntry } from '#shared/graphql/types.ts'
import type { DeepPartial } from '#shared/types/utils.ts'

export default (): DeepPartial<AutocompleteSearchRecipientEntry> => ({
  __typename: 'AutocompleteSearchRecipientEntry',
  icon: null,
})
