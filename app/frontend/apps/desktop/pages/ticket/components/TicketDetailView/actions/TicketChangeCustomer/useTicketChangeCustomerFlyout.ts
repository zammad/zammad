// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useFlyout } from '#desktop/components/CommonFlyout/useFlyout.ts'
import type { TicketInformation } from '#desktop/entities/ticket/types.ts'

export const TICKET_CHANGE_CUSTOMER_FLYOUT_NAME = 'ticket-change-customer'

export const useTicketChangeCustomerFlyout = (ticket?: TicketInformation['ticket']) => {
  const { open } = useFlyout({
    name: TICKET_CHANGE_CUSTOMER_FLYOUT_NAME,
    component: () => import('./TicketChangeCustomerFlyout.vue'),
  })

  return { openChangeCustomerFlyout: () => open({ ticket }) }
}
