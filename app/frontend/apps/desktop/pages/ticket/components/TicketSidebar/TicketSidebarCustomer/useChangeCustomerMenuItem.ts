// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useTicketView } from '#shared/entities/ticket/composables/useTicketView.ts'

import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'
import type { TicketInformation } from '#desktop/entities/ticket/types.ts'
import {
  TICKET_CHANGE_CUSTOMER_FLYOUT_NAME,
  useTicketChangeCustomerFlyout,
} from '#desktop/pages/ticket/components/TicketDetailView/actions/TicketChangeCustomer/useTicketChangeCustomerFlyout.ts'
import { useTicketInformation } from '#desktop/pages/ticket/composables/useTicketInformation.ts'
import {
  type TicketSidebarContext,
  TicketSidebarScreenType,
} from '#desktop/pages/ticket/types/sidebar.ts'

import type { ComputedRef } from 'vue'

export const useChangeCustomerMenuItem = (context: TicketSidebarContext): MenuItem => {
  let ticket: TicketInformation['ticket'] | undefined
  let isTicketAgent: ComputedRef<boolean>
  let isTicketEditable: ComputedRef<boolean>

  // :TODO find a way to provide the ticket via prop
  if (context.screenType === TicketSidebarScreenType.TicketDetailView) {
    ;({ ticket } = useTicketInformation())
    ;({ isTicketAgent, isTicketEditable } = useTicketView(ticket))
  }

  const { openChangeCustomerFlyout } = useTicketChangeCustomerFlyout(ticket)

  return {
    key: TICKET_CHANGE_CUSTOMER_FLYOUT_NAME,
    label: __('Change customer'),
    icon: 'user',
    show: () => Boolean(ticket && isTicketAgent.value && isTicketEditable.value),
    onClick: () => openChangeCustomerFlyout(),
  }
}
