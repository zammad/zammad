// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { NotificationTypes } from '#shared/components/CommonNotifications/types.ts'
import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import { useConfirmation } from '#shared/composables/useConfirmation.ts'
import { handleUserErrors } from '#shared/errors/utils.ts'
import { MutationHandler } from '#shared/server/apollo/handler/index.ts'

import type { AdminListItem, AdminListPageConfig } from './types.ts'

/**
 * Deletes a row after a confirmation. A record other objects still refer to is refused by the server, which names them.
 */
export const useAdminDelete = (config: AdminListPageConfig, onSuccess: () => void) => {
  if (!config.delete) return { remove: undefined }

  const { mutation, title, text, successMessage, errorMessage } = config.delete

  const { waitForConfirmation } = useConfirmation()
  const { notify } = useNotifications()

  const deleteHandler = new MutationHandler(mutation({}), {
    errorNotificationMessage: errorMessage,
  })

  const remove = async (item: AdminListItem) => {
    const confirmed = await waitForConfirmation(text, {
      confirmationVariant: 'delete',
      headerTitle: title,
      buttonLabel: title,
      textPlaceholder: [String(item.name ?? '')],
    })
    if (!confirmed) return

    // A refusal of the server, e.g. for a record still in use, comes as a user error with its reason.
    const result = await deleteHandler.send({ id: item.id }).catch(handleUserErrors)
    if (!result) return

    notify({
      id: `${config.name}-deleted`,
      type: NotificationTypes.Success,
      message: successMessage,
    })

    onSuccess()
  }

  return { remove }
}
