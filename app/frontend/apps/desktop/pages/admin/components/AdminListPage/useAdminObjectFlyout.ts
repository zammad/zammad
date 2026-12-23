// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { defineFormSchema } from '#shared/form/defineFormSchema.ts'

import { openFlyout } from '#desktop/components/CommonFlyout/useFlyout.ts'
import { useFlyoutObjectForm } from '#desktop/components/CommonFlyoutObjectForm/useFlyoutObjectForm.ts'

import type { AdminFormScreen, AdminListItem, AdminListPageConfig } from './types.ts'

/**
 * Create and edit flyout of an admin list, with the form built from the entity attributes.
 */
export const useAdminObjectFlyout = (config: AdminListPageConfig, onSuccess: () => void) => {
  const flyoutName = `admin-${config.name.toLowerCase()}-flyout`

  useFlyoutObjectForm(flyoutName, config.entity)

  const open = (screen: AdminFormScreen, object?: Record<string, unknown>) =>
    openFlyout(flyoutName, {
      name: flyoutName,
      title: screen === 'create' ? config.labels.createTitle : config.labels.editTitle,
      icon: config.icon,
      type: config.entity,
      object,
      mutation: screen === 'create' ? config.form.addMutation : config.form.updateMutation,
      schema: defineFormSchema([
        {
          isLayout: true,
          component: 'FormGroup',
          children: config.form.fields
            ? // `fields` builds new nodes on every call, so they can take the entity in place.
              config.form
                .fields(screen)
                .map((field) => Object.assign(field, { entity: config.entity }))
            : [{ screen, entity: config.entity }],
        },
      ]),
      formChangeFields: config.form.changeFields,
      formUpdaterId: config.form.formUpdaterId?.[screen],
      errorNotificationMessage:
        screen === 'create' ? config.labels.createError : config.labels.updateError,
      footerActionOptions: {
        actionLabel: screen === 'create' ? __('Create') : __('Update'),
      },
      onSuccess,
    })

  return {
    openCreate: () => open('create'),
    openEdit: (item: AdminListItem) => open('edit', item),
    openClone: (item: AdminListItem) => open('create', config.clone?.(item)),
  }
}
