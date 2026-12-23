<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { isEqual, pick } from 'lodash-es'
import { computed, ref, watch } from 'vue'

import { NotificationTypes } from '#shared/components/CommonNotifications/types.ts'
import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import Form from '#shared/components/Form/Form.vue'
import type { FormFieldValue, FormValues } from '#shared/components/Form/types.ts'
import { useForm } from '#shared/components/Form/useForm.ts'
import getFieldFromAttribute from '#shared/entities/core/attributes/form/getFieldFromAttribute.ts'
import getFieldResolver from '#shared/entities/core/attributes/form/resolver/getFieldResolver.ts'
import type { EntityAttribute } from '#shared/entities/core/attributes/types/store.ts'
import UserError from '#shared/errors/UserError.ts'
import type { SettingsQuery } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'
import { MutationHandler } from '#shared/server/apollo/handler/index.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import { useSettingUpdateMutation } from '#desktop/pages/admin/graphql/mutations/settingUpdate.api.ts'

interface Props {
  setting: SettingsQuery['settings'][number]
  /**
   * The page of the setting in the classic interface, for a setting this page cannot edit yet.
   */
  classicInterfaceLink: string
}

const props = defineProps<Props>()

const emit = defineEmits<{
  'open-classic-interface': []
}>()

const openClassicInterface = (event: MouseEvent) => {
  event.preventDefault()
  emit('open-classic-interface')
}

const attributes = computed(() => (props.setting.attributes || []) as EntityAttribute[])

// The title and the description are shown above a single field, as on the legacy page.
const schema = computed(() =>
  attributes.value.map((attribute) => ({
    ...getFieldFromAttribute(undefined, attribute),
    labelSrOnly: attributes.value.length === 1,
  })),
)

const fieldNames = computed(() => attributes.value.map((attribute) => attribute.name))

// A setting of toggles and selects saves on change, one with a typed value waits for its own save button.
const savesOnChange = computed(() =>
  attributes.value.every((attribute) => getFieldResolver(undefined, attribute).commitsOnChange),
)

// A setting with a single field holds the plain value, one with several fields a hash of them.
const initialValues = computed<FormValues>(() => {
  if (fieldNames.value.length === 1) return { [fieldNames.value[0]]: props.setting.value }

  return pick(props.setting.value || {}, fieldNames.value)
})

const valueFrom = (formData: FormValues) => {
  // The legacy form saves an emptied field as an empty string.
  if (fieldNames.value.length === 1) return formData[fieldNames.value[0]] ?? ''

  return pick(formData, fieldNames.value)
}

const { form, formNodeId, values, isDirty, canSubmit, formReset } = useForm()

// Another admin may save the setting meanwhile: fields being edited keep their draft.
watch(initialValues, (newValues) => {
  if (isEqual(values.value, newValues) && !isDirty.value) return

  formReset({ values: newValues }, { resetDirty: false })
})

const updateMutation = new MutationHandler(useSettingUpdateMutation(), {
  errorNotificationMessage: i18n.t(
    'The setting "%s" could not be saved.',
    i18n.t(props.setting.title),
  ),
})

const { notify } = useNotifications()

// Failed requests are reported by the handler; rejected changes by their message here.
const save = async (formData: FormValues) => {
  try {
    const result = await updateMutation.send({
      name: props.setting.name,
      value: valueFrom(formData),
    })
    if (!result) return false
  } catch (error) {
    if (error instanceof UserError)
      notify({
        id: `admin-setting-${props.setting.name}-error`,
        type: NotificationTypes.Error,
        message: __('The setting "%s" could not be saved: %s'),
        messagePlaceholder: [i18n.t(props.setting.title), error.getFirstErrorMessage()],
      })

    return false
  }

  return true
}

const notifySaved = () =>
  notify({
    id: `admin-setting-${props.setting.name}`,
    type: NotificationTypes.Success,
    message: __('The setting "%s" has been saved.'),
    messagePlaceholder: [i18n.t(props.setting.title)],
  })

// Locked while saving: a change made meanwhile would be compared with the value saved before.
const savingOnChange = ref(false)

const saveOnChange = async (fieldName: string, newValue: FormFieldValue) => {
  if (!savesOnChange.value) return
  if (isEqual(newValue, initialValues.value[fieldName])) return

  // The form's values take the change only after this event.
  const formData = { ...values.value, [fieldName]: newValue }

  savingOnChange.value = true
  const saved = await save(formData)
  savingOnChange.value = false

  if (!saved) {
    formReset({ values: initialValues.value })
    return
  }

  formReset({ values: formData })
  notifySaved()
}

// The form runs this for valid values only, and keeps a rejected change for a retry.
const submit = async (formData: FormValues) => {
  if (!isDirty.value || !(await save(formData))) return false

  notifySaved()
}

const discard = () => formReset({ values: initialValues.value })

defineExpose({ isDirty, discard })
</script>

<template>
  <section class="flex flex-col gap-1" :aria-labelledby="`setting-${setting.name}-title`">
    <CommonLabel :id="`setting-${setting.name}-title`" role="heading" aria-level="2" size="large">
      {{ $t(setting.title) }}
    </CommonLabel>
    <CommonLabel
      v-if="setting.description"
      size="small"
      class="text-stone-200! dark:text-neutral-500!"
    >
      {{ $t(setting.description) }}
    </CommonLabel>

    <div
      v-if="attributes.length"
      class="mt-1 flex gap-2"
      :class="attributes.length === 1 ? 'items-start' : 'flex-col'"
    >
      <Form
        ref="form"
        class="grow"
        :schema="schema"
        :initial-values="initialValues"
        :disabled="savingOnChange"
        @changed="saveOnChange"
        @submit="submit"
      />
      <CommonButton
        v-if="!savesOnChange"
        class="shrink-0"
        :class="{ 'self-end': attributes.length > 1 }"
        type="submit"
        variant="submit"
        size="medium"
        :form="formNodeId"
        :disabled="!canSubmit"
      >
        {{ $t('Save') }}
      </CommonButton>
    </div>
    <CommonLabel v-else class="mt-1 block!">
      {{ $t('This setting can only be changed in the classic interface for now.') }}
      <CommonLink :link="classicInterfaceLink" external @click="openClassicInterface">
        {{ $t('Open in the classic interface') }}
      </CommonLink>
    </CommonLabel>
  </section>
</template>
