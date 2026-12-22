// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getEntityNameFromObject } from '../utils/eventHelpers.ts'
import { getAttributeNameFromEvent } from '../utils/historyEventAttributeNames.ts'

import type { EventActionModule } from '../types.ts'

export default <EventActionModule>{
  name: 'added',
  actionName: 'added',
  content: (event) => {
    return {
      entityName: getEntityNameFromObject(event.object),
      attributeName: getAttributeNameFromEvent(event),
      details: event.changes?.to || '',
    }
  },
}
