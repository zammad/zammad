<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { ref, toRef, useTemplateRef } from 'vue'

import Form from '#shared/components/Form/Form.vue'
import type { FormSchemaField, FormSubmitData } from '#shared/components/Form/types.ts'
import { useForm } from '#shared/components/Form/useForm.ts'
import { useTicketChangeCustomer } from '#shared/entities/ticket/composables/useTicketChangeCustomer.ts'
import { useTicketFormOrganizationHandler } from '#shared/entities/ticket/composables/useTicketFormOrganizationHandler.ts'
import type { TicketById, TicketCustomerUpdateFormData } from '#shared/entities/ticket/types.ts'
import { defineFormSchema } from '#shared/form/defineFormSchema.ts'
import { EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { useSessionStore } from '#shared/stores/session.ts'

import CommonFlyout from '#desktop/components/CommonFlyout/CommonFlyout.vue'
import { closeFlyout } from '#desktop/components/CommonFlyout/useFlyout.ts'
import { useTicketCreateCustomer } from '#desktop/pages/ticket/composables/useTicketCreateCustomer.ts'

import { TICKET_CHANGE_CUSTOMER_FLYOUT_NAME } from './useTicketChangeCustomerFlyout.ts'

interface Props {
  ticket: TicketById
}

const props = defineProps<Props>()

const { form } = useForm()
const flyout = useTemplateRef('flyout')
const { createCustomerLink, isUserCreateFlyoutOpened } = useTicketCreateCustomer(form, (open) =>
  flyout.value?.replaceWith(open),
)

const session = useSessionStore()

const formSchema = defineFormSchema([
  {
    name: 'customer_id',
    entity: EnumObjectManagerObjects.Ticket,
    required: true,
  },
  {
    show: false,
    name: 'organization_id',
    entity: EnumObjectManagerObjects.Ticket,
  },
])

const changeFields = ref<Record<string, Partial<FormSchemaField>>>(
  session.hasPermission(['ticket.agent', 'admin.user'])
    ? { customer_id: { props: createCustomerLink } }
    : {},
)

const { changeCustomer } = useTicketChangeCustomer(toRef(props, 'ticket'), {
  onSuccess: () => closeFlyout(TICKET_CHANGE_CUSTOMER_FLYOUT_NAME),
})
</script>

<template>
  <CommonFlyout
    ref="flyout"
    header-icon="user"
    no-close-on-action
    :name="TICKET_CHANGE_CUSTOMER_FLYOUT_NAME"
    :suspended="isUserCreateFlyoutOpened"
    :header-title="__('Change customer')"
    :form="form"
    :footer-action-options="{
      actionButton: {
        type: 'submit',
      },
    }"
    @activated="form?.formNode?.emit('autofocus')"
  >
    <Form
      :id="`form-change-customer-${ticket.internalId}`"
      ref="form"
      should-autofocus
      :handlers="[useTicketFormOrganizationHandler()]"
      :initial-entity-object="ticket"
      use-entity-attributes
      :schema="formSchema"
      :change-fields="changeFields"
      @submit="changeCustomer($event as FormSubmitData<TicketCustomerUpdateFormData>)"
    />
  </CommonFlyout>
</template>
