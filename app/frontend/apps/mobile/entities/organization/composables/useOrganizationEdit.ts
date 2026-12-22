// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { reactive } from 'vue'

import { AutocompleteSearchUserDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.api.ts'
import type { FormSchemaField } from '#shared/components/Form/types.ts'
import { sharingRoleOptionsPlugin } from '#shared/entities/organization/form/sharingRoleOptionsPlugin.ts'
import { useOrganizationUpdateMutation } from '#shared/entities/organization/graphql/mutations/update.api.ts'
import type { EditableOrganization } from '#shared/entities/organization/types.ts'
import { defineFormSchema } from '#shared/form/defineFormSchema.ts'
import { EnumFormUpdaterId, EnumObjectManagerObjects } from '#shared/graphql/types.ts'
import { i18n } from '#shared/i18n.ts'

import { useDialogObjectForm } from '#mobile/components/CommonDialogObjectForm/useDialogObjectForm.ts'

export const useOrganizationEdit = () => {
  const dialog = useDialogObjectForm('organization-edit', EnumObjectManagerObjects.Organization)

  const schema = defineFormSchema(
    [
      {
        name: 'name',
        required: true,
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
      {
        name: 'sharing_mode',
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
      // The ticket sharing pickers are no object-manager attributes: the form updater sends their
      //   options and selection, Core Workflow shows the one of the chosen mode.
      {
        name: 'sharing_role_ids',
        type: 'select',
        label: __('Shared with roles'),
        props: {
          multiple: true,
          noOptionsLabelTranslation: true,
          sorting: 'label',
        },
        plugins: [
          // The count follows the translated name, so that the name alone is looked up.
          sharingRoleOptionsPlugin((option, memberCount) => ({
            ...option,
            label: `${i18n.t(option.label)} (${memberCount})`,
          })),
        ],
      },
      {
        name: 'sharing_member_ids',
        type: 'autocomplete',
        label: __('Shared with members'),
        props: {
          multiple: true,
          gqlQuery: AutocompleteSearchUserDocument,
          noOptionsLabelTranslation: true,
        },
      },
      {
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
      {
        name: 'active',
        required: true,
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
    ],
    { showDirtyMark: true },
  )

  const openEditOrganizationDialog = async (organization: EditableOrganization) => {
    const formChangeFields = reactive<Record<string, Partial<FormSchemaField>>>({
      sharing_member_ids: {
        props: {
          additionalQueryParams: {
            organizationId: organization.id,
          },
        },
      },
      domain: {
        required: !!organization.domainAssignment,
      },
      note: {
        props: {
          meta: {
            mentionText: {
              disabled: true,
            },
            mentionKnowledgeBase: {
              disabled: true,
            },
            mentionUser: {
              disabled: true,
            },
          },
        },
      },
    })

    dialog.openDialog({
      object: organization,
      schema,
      mutation: useOrganizationUpdateMutation,
      formChangeFields,
      onChangedField: (fieldName, newValue) => {
        if (fieldName === 'domain_assignment') {
          // TODO: Can be changed when we have the new toggle field (currently the value can also be a string).
          formChangeFields.domain.required =
            (typeof newValue === 'boolean' && newValue) || newValue === 'true'
        }
      },
      formUpdaterId: EnumFormUpdaterId.FormUpdaterUpdaterOrganizationEdit,
      errorNotificationMessage: __('Organization could not be updated.'),
    })
  }

  return { openEditOrganizationDialog }
}
