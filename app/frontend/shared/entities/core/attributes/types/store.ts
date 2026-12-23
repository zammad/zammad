// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { FormSchemaField } from '#shared/components/Form/types.ts'
import type { EntityName } from '#shared/entities/useEntity.ts'
import type {
  EnumObjectManagerObjects,
  ObjectManagerFrontendAttribute,
  PolicyDefault,
} from '#shared/graphql/types.ts'

import type { JsonValue } from 'type-fest'
import type { ComputedRef, Ref } from 'vue'

export interface EntityAttribute extends ObjectManagerFrontendAttribute {
  id?: string
  isStatic?: boolean
  // Kept out of the advanced search filters, e.g. a selection that only a form submits.
  isFilterable?: boolean
  dataOption?: {
    display_config?: string
    translate?: boolean
    permission?: string | string[]
    relation?: string
    belongs_to?: string
    item_class?: string
    [index: string]: JsonValue | undefined
  }
}

export interface EntityClientAttributes {
  name: EntityName
  attributes: EntityAttribute[]
}

export interface EntityPolicyBasedAttributeScreenMapper<TPolicy = PolicyDefault> {
  name: EnumObjectManagerObjects
  mappings: {
    [key: string]: (policy: TPolicy) => string
  }
}

type OperatorName = string

export type OperatorFilterProps = Record<OperatorName, Record<string, unknown>>

export interface FilterAttribute {
  name: string
  label: string
  // Optional `%s` placeholders for `label`, interpolated (and themselves
  // translated) at label output — e.g. the accounted-time unit from config.
  labelPlaceholder?: string[]
  operators: string[]
  operatorFilterProps?: OperatorFilterProps
  // Two independent relation signals (set by the resolver):
  // - `relation`: target entity name (e.g. 'User', 'Organization'). Marks the
  //   value as a foreign-key ID — downstream code coerces such values to
  //   integers when restoring from URL state.
  // - `autocompleteFilterType`: FormKit field type used to *pick* the value
  //   (e.g. 'customer', 'agent', 'tags'). Decides the UI strategy — when set,
  //   options are fetched per keystroke instead of pre-resolved by the form
  //   updater.
  // The two can co-exist (customer/agent/organization carry both); tags only
  // sets autocompleteFilterType, since tag values are strings, not IDs.
  relation?: string
  autocompleteFilterType?: string
  // Resolved FormKit field type of the attribute (e.g. 'date', 'datetime',
  // 'number'), straight from its FieldResolver. Lets shared operators (e.g.
  // `in range`) pick the right value-input field type and props without a
  // per-type operator variant.
  attributeFieldType?: string
}

export interface EntityAttributesState {
  attributes: ComputedRef<EntityAttribute[]>
  screens: ComputedRef<Record<string, string[]>>
  attributesLookup: ComputedRef<Map<string, EntityAttribute>>
  filterAttributes: ComputedRef<FilterAttribute[]>
  formFieldAttributesLookup: ComputedRef<Map<string, FormSchemaField>>
  loading: Ref<boolean>
}
