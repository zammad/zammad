// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import createInput from '#shared/form/core/createInput.ts'
import defaultEmptyValueArray from '#shared/form/features/defaultEmptyValueArray.ts'
import formUpdaterTrigger from '#shared/form/features/formUpdaterTrigger.ts'

import FieldSelectionListInput from './FieldSelectionListInput.vue'

import type { SelectionListProps, SelectionListValue } from './types.ts'
import type { FormKitNode } from '@formkit/core'
import type { FormKitBaseSlots, FormKitInputs } from '@formkit/inputs'

declare module '@formkit/inputs' {
  // oxlint-disable eslint(no-unused-vars)
  interface FormKitInputProps<Props extends FormKitInputs<Props>> {
    selectionList: SelectionListProps & {
      type: 'selectionList'
      value?: SelectionListValue | null
    }
  }

  interface FormKitInputSlots<Props extends FormKitInputs<Props>> {
    selectionList: FormKitBaseSlots<Props>
  }
}

// The value is always a list, which the empty value and the value helpers read from this prop.
const alwaysMultiple = (node: FormKitNode) => {
  node.props.multiple = true
}

const fieldDefinition = createInput(
  FieldSelectionListInput,
  [
    'multiple',
    'options',
    'gqlQuery',
    'additionalQueryParams',
    'emptyLabel',
    'addLabel',
    'removeLabel',
    'filterAttributes',
    'historicalOptions',
    'noOptionsLabelTranslation',
  ],
  {
    features: [alwaysMultiple, defaultEmptyValueArray, formUpdaterTrigger()],
  },
)

export default {
  fieldType: 'selectionList',
  definition: fieldDefinition,
}
