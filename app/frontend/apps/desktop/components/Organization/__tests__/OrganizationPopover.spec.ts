// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { within } from '@testing-library/vue'
import { flushPromises } from '@vue/test-utils'
import { computed } from 'vue'

import renderComponent from '#tests/support/components/renderComponent.ts'
import { waitForNextTick } from '#tests/support/utils.ts'

import { EnumOrganizationSharingMode } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import QueryHandler from '#shared/server/apollo/handler/QueryHandler.ts'

import { mockOrganizationInfoForPopoverQuery } from '../OrganizationPopoverWithTrigger/graphql/queries/organizationInfoForPopover.mocks.ts'
import OrganizationPopover from '../OrganizationPopoverWithTrigger/OrganizationPopover.vue'

import '#tests/graphql/builders/mocks.ts'

describe('OrganizationPopover', () => {
  it('shows a skeleton when user info is not available', async () => {
    vi.useFakeTimers()

    vi.spyOn(QueryHandler.prototype, 'loadingWithoutCachedResult').mockReturnValue(
      computed(() => true),
    )
    const wrapper = renderComponent(OrganizationPopover, {
      props: {
        organizationAvatar: {
          id: '2',
          name: 'Dummy Organization',
          active: true,
          vip: false,
        },
      },
      router: true,
      form: true,
    })

    await flushPromises()
    await vi.advanceTimersByTimeAsync(0)
    await waitForNextTick()

    expect(wrapper.getAllByRole('progressbar').length).toBeGreaterThan(0)

    vi.useRealTimers()
    vi.resetAllMocks()
    await vi.dynamicImportSettled()
  })

  describe('ticket sharing', () => {
    const renderPopover = (organization: Record<string, unknown>) => {
      mockOrganizationInfoForPopoverQuery({
        organization: {
          id: convertToGraphQLId('Organization', 2),
          internalId: 2,
          name: 'Dummy Organization',
          active: true,
          vip: false,
          allMembers: { edges: [], totalCount: 0 },
          sharingRoles: { totalCount: 0 },
          sharingMembers: { totalCount: 0 },
          ...organization,
        },
      })

      return renderComponent(OrganizationPopover, {
        props: {
          organizationAvatar: {
            id: convertToGraphQLId('Organization', 2),
            name: 'Dummy Organization',
            active: true,
            vip: false,
          },
        },
        router: true,
        form: true,
      })
    }

    it('shows the mode with the number of selected members', async () => {
      const wrapper = renderPopover({
        sharingMode: EnumOrganizationSharingMode.PerMember,
        sharingMembers: { totalCount: 2 },
      })

      const label = await wrapper.findByText('Ticket sharing')

      expect(label.parentElement).toHaveTextContent('Per member (2)')
    })

    it('shows the mode everyone without a number', async () => {
      const wrapper = renderPopover({ sharingMode: EnumOrganizationSharingMode.Everyone })

      const row = (await wrapper.findByText('Ticket sharing')).parentElement as HTMLElement

      expect(within(row).getByText('Everyone')).toBeInTheDocument()
      expect(row).not.toHaveTextContent('(')
    })

    it('shows no sharing mode without the attribute', async () => {
      const wrapper = renderPopover({
        sharingMode: null,
        sharingRoles: null,
        sharingMembers: null,
      })

      expect(await wrapper.findByText('Dummy Organization')).toBeInTheDocument()
      expect(wrapper.queryByText('Ticket sharing')).not.toBeInTheDocument()
    })
  })
})
