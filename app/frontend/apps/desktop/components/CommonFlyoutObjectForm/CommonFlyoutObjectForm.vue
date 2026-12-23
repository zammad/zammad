<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { merge } from 'lodash-es'
import { computed, useTemplateRef } from 'vue'

import Form from '#shared/components/Form/Form.vue'
import type {
  FormFieldValue,
  FormSchemaField,
  FormSchemaNode,
  FormSubmitData,
} from '#shared/components/Form/types.ts'
import { useForm } from '#shared/components/Form/useForm.ts'
import { useEntityAttributeFormData } from '#shared/entities/core/attributes/composables/useEntityAttributeFormData.ts'
import { useEntityAttributes } from '#shared/entities/core/attributes/composables/useEntityAttributes.ts'
import { isObjectManagerEntity } from '#shared/entities/core/attributes/stores/entityAttributes.ts'
import { flattenObjectAttributeValues } from '#shared/entities/core/attributes/utils.ts'
import type { EntityName } from '#shared/entities/useEntity.ts'
import type { EnumFormUpdaterId } from '#shared/graphql/types.ts'
import { MutationHandler } from '#shared/server/apollo/handler/index.ts'
import type { OperationMutationFunction } from '#shared/types/server/apollo/handler.ts'
import type { ObjectLike } from '#shared/types/utils.ts'
import getUuid from '#shared/utils/getUuid.ts'

import CommonFlyout from '#desktop/components/CommonFlyout/CommonFlyout.vue'

import type { ActionFooterOptions } from '../CommonFlyout/types'

export interface Props {
  name: string
  type: EntityName
  errorNotificationMessage?: string
  mutation: OperationMutationFunction
  schema: FormSchemaNode[]
  formChangeFields?: Record<string, Partial<FormSchemaField>>
  formUpdaterId?: EnumFormUpdaterId
  object?: ObjectLike
  title?: string
  icon?: string
  replacement?: boolean
  footerActionOptions?: ActionFooterOptions
}

const props = defineProps<Props>()

const emit = defineEmits<{
  success: [data: unknown]
  error: []
  'changed-field': [fieldName: string, newValue: FormFieldValue, oldValue: FormFieldValue]
}>()

const footerOptions = computed(() =>
  merge(props.footerActionOptions || {}, {
    actionButton: {
      type: 'submit',
    },
  }),
)

const updateMutation = new MutationHandler(props.mutation({}), {
  errorNotificationMessage: props.errorNotificationMessage,
})

const { form } = useForm()

const flyout = useTemplateRef('flyout')

// Generate a unique form ID to prevent state sharing between multiple flyout instances
// Formkit relies on it to manage form state internally and not reuse the same form in memory
const formNodeId = computed(() => `${props.name}-${getUuid()}`)

const objectAttributes = flattenObjectAttributeValues(props.object?.objectAttributeValues)

const initialFlatObject = {
  ...props.object,
  ...objectAttributes,
}

const { attributesLookup: entityAttributesLookup } = useEntityAttributes(props.type)

const changedFormField = (
  fieldName: string,
  newValue: FormFieldValue,
  oldValue: FormFieldValue,
) => {
  emit('changed-field', fieldName, newValue, oldValue)
}

const saveObject = async (formData: FormSubmitData) => {
  const { internalObjectAttributeValues, additionalObjectAttributeValues } =
    useEntityAttributeFormData(props.type, entityAttributesLookup.value, formData)

  const result = await updateMutation.send({
    ...(props.object?.id && { id: props.object.id }),
    input: {
      ...internalObjectAttributeValues,
      ...(isObjectManagerEntity(props.type) && {
        objectAttributeValues: additionalObjectAttributeValues,
      }),
    },
  })

  if (result) {
    emit('success', result)
    await flyout.value?.dismiss()
  } else {
    emit('error')
  }
}
</script>

<template>
  <CommonFlyout
    ref="flyout"
    :replacement="replacement"
    :name="name"
    :header-title="title"
    :header-icon="icon"
    :form="form"
    :footer-action-options="footerOptions"
    size="large"
    no-close-on-action
  >
    <Form
      :id="formNodeId"
      ref="form"
      class="pt-4 pb-6"
      should-autofocus
      use-entity-attributes
      :schema="schema"
      :initial-entity-object="initialFlatObject"
      :change-fields="formChangeFields"
      :form-updater-id="formUpdaterId"
      @changed="changedFormField"
      @submit="saveObject"
    />
  </CommonFlyout>
</template>
