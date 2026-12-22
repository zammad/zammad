// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { AutocompleteSearchUserDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/user.api.ts'
import type { FormSchemaField } from '#shared/components/Form/types.ts'
import { sharingRoleOptionsPlugin } from '#shared/entities/organization/form/sharingRoleOptionsPlugin.ts'
import { useOrganizationUpdateMutation } from '#shared/entities/organization/graphql/mutations/update.api.ts'
import type { EditableOrganization } from '#shared/entities/organization/types.ts'
import { defineFormSchema } from '#shared/form/defineFormSchema.ts'
import { EnumFormUpdaterId, EnumObjectManagerObjects } from '#shared/graphql/types.ts'

import { openFlyout } from '#desktop/components/CommonFlyout/useFlyout.ts'
import { useFlyoutObjectForm } from '#desktop/components/CommonFlyoutObjectForm/useFlyoutObjectForm.ts'

const ORGANIZATION_EDIT_FLYOUT_NAME = 'organization-edit-flyout'

const organizationEditFormSchema = defineFormSchema([
  {
    isLayout: true,
    component: 'FormGroup',
    children: [
      {
        name: 'name',
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
      {
        name: 'sharing_mode',
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
      // The ticket sharing pickers are no object-manager attributes: the form updater sends their
      //   selection, Core Workflow shows the one of the chosen mode.
      {
        name: 'sharing_role_ids',
        type: 'selectionList',
        label: __('Shared with roles'),
        props: {
          emptyLabel: __('No roles added yet.'),
          addLabel: __('Add role'),
          removeLabel: __('Remove role'),
        },
        plugins: [
          sharingRoleOptionsPlugin((option, memberCount) => ({
            ...option,
            secondaryLabel: `(${memberCount})`,
          })),
        ],
      },
      {
        name: 'sharing_member_ids',
        type: 'selectionList',
        label: __('Shared with members'),
        props: {
          gqlQuery: AutocompleteSearchUserDocument,
          noOptionsLabelTranslation: true,
          filterAttributes: ['user.email'],
          emptyLabel: __('No members added yet.'),
          addLabel: __('Add member'),
          removeLabel: __('Remove member'),
        },
      },
      {
        screen: 'edit',
        entity: EnumObjectManagerObjects.Organization,
      },
    ],
  },
])

const buildOrganizationEditFormChangeFields = (
  organization: EditableOrganization,
): Record<string, Partial<FormSchemaField>> => {
  const noteMetaDisabled = {
    mentionText: {
      disabled: true,
    },
    mentionKnowledgeBase: {
      disabled: true,
    },
    mentionUser: {
      disabled: true,
    },
  }

  return {
    sharing_member_ids: {
      props: {
        additionalQueryParams: {
          organizationId: organization.id,
        },
      },
    },
    note: {
      props: {
        meta: noteMetaDisabled,
      },
    },
  }
}

export const openOrganizationEditFlyout = async (
  organization: EditableOrganization,
  options?: { title: string },
) => {
  const formChangeFields = buildOrganizationEditFormChangeFields(organization)

  return openFlyout(ORGANIZATION_EDIT_FLYOUT_NAME, {
    name: ORGANIZATION_EDIT_FLYOUT_NAME,
    title: options?.title ?? __('Edit organization'),
    icon: 'buildings',
    type: EnumObjectManagerObjects.Organization,
    object: organization,
    mutation: useOrganizationUpdateMutation,
    schema: organizationEditFormSchema,
    formChangeFields,
    formUpdaterId: EnumFormUpdaterId.FormUpdaterUpdaterOrganizationEdit,
    errorNotificationMessage: __('Organization could not be updated.'),
  })
}

export const useOrganizationEdit = () => {
  useFlyoutObjectForm(ORGANIZATION_EDIT_FLYOUT_NAME, EnumObjectManagerObjects.Organization)

  return { openOrganizationEditFlyout }
}
