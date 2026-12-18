// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { LocalesQuery } from '#shared/graphql/types.ts'

// Without `id`: the built-in fallback locale is no record.
export type LocaleData = Omit<LocalesQuery['locales'][number], 'id'>
