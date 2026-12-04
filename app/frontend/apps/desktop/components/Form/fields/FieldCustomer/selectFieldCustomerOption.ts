// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { nextTick } from 'vue'

import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import type { AutoCompleteCustomerGenericOption } from '#shared/components/Form/fields/FieldCustomer/types.ts'

import type { FormKitNode } from '@formkit/core'

// Selects a customer the field has not searched for, e.g. one just created: the field labels
//   its value only from its options, so the option has to be there before the value.
export const selectFieldCustomerOption = async (
  node: FormKitNode,
  option: AutoCompleteOption | AutoCompleteCustomerGenericOption,
) => {
  node.props.options = [...(node.props.options || []), option]

  await nextTick()

  node.input(option.value, false)
}
