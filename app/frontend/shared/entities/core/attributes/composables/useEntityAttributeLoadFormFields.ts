// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { computed } from 'vue'

import type { EntityName } from '#shared/entities/useEntity.ts'

import { useEntityAttributes } from './useEntityAttributes.ts'

export const useEntityAttributeLoadFormFields = (entityAttributeEntities: EntityName[]) => {
  const entityAttributesByEntity: Partial<
    Record<EntityName, ReturnType<typeof useEntityAttributes>>
  > = {}

  entityAttributeEntities.forEach((object) => {
    entityAttributesByEntity[object] = useEntityAttributes(object)
  })

  const entityAttributesLoading = computed(() => {
    let loading = false

    const usedObjects = Object.keys(entityAttributesByEntity) as EntityName[]

    usedObjects.forEach((object: EntityName) => {
      if (
        (entityAttributesByEntity[object] as ReturnType<typeof useEntityAttributes>)
          .formFieldAttributesLookup.value.size === 0
      ) {
        loading = true
      }
    })

    return loading
  })

  return {
    entityAttributesLoading,
  }
}
