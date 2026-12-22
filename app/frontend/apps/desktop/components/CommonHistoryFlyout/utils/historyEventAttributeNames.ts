// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { HistoryRecordEvent } from '#shared/graphql/types.ts'
import type { DeepPartial } from '#shared/types/utils.ts'
import { capitalize } from '#shared/utils/formatter.ts'

import { getEntityFromObject } from './eventHelpers.ts'

// The ticket sharing selections are no object attributes, so their names are not looked up.
const eventAttributeNames: Record<string, string> = {
  'Organization.sharing_roles': __('Shared with roles'),
  'Organization.sharing_members': __('Shared with members'),
}

export const getAttributeNameFromEvent = (event: DeepPartial<HistoryRecordEvent>) => {
  if (!event.attribute) return ''

  return (
    eventAttributeNames[`${getEntityFromObject(event.object)}.${event.attribute}`] ??
    capitalize(event.attribute)
  )
}
