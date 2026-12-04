// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { FormRefParameter } from '#shared/components/Form/types.ts'
import type { User, UserAddMutation } from '#shared/graphql/types.ts'

import { selectFieldCustomerOption } from '#desktop/components/Form/fields/FieldCustomer/selectFieldCustomerOption.ts'
import { useFieldCustomerOption } from '#desktop/components/Form/fields/FieldCustomer/useFieldCustomerOption.ts'
import { useUserCreate } from '#desktop/entities/user/composables/useUserCreate.ts'

export const useTicketCreateCustomer = (
  form: FormRefParameter,
  replaceFlyout?: (open: () => Promise<void>) => void,
) => {
  const { openUserCreateFlyout, isUserCreateFlyoutOpened } = useUserCreate()

  const createCustomerLink = {
    link: '#',
    linkLabel: __('Create new customer'),
    linkIcon: 'user-add',
    onLinkClick: (event: MouseEvent) => {
      event.preventDefault()
      if (isUserCreateFlyoutOpened.value) return

      const open = () =>
        openUserCreateFlyout({
          replacement: !!replaceFlyout,
          title: __('Create new customer'),
          onSuccess: (data) => {
            const user = (data as UserAddMutation).userAdd?.user as User | undefined
            const customerNode = form.value?.getNodeByName('customer_id')
            if (user && customerNode)
              return selectFieldCustomerOption(customerNode, useFieldCustomerOption(user))
          },
        })
      return replaceFlyout ? replaceFlyout(open) : open()
    },
  }

  return { createCustomerLink, isUserCreateFlyoutOpened }
}
