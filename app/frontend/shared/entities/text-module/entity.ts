// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { type TextModule } from '#shared/graphql/types.ts'

import type { EntityPlugin } from '../useEntity.ts'

const textModuleEntity: EntityPlugin<TextModule> = {
  name: 'TextModule',
  display: (object) => object.name || '',
}

export default textModuleEntity
