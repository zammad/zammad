// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { page } from 'vitest/browser'
import { defineComponent, h } from 'vue'
import { RouterView, useRouter } from 'vue-router'

import { mountComponent } from '#tests/browser/utils.ts'

import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { mockUserCurrentDeviceListQuery } from '../graphql/queries/userCurrentDeviceList.mocks.ts'
import { personalSettingRoutes } from '../views/PersonalSetting/plugins/index.ts'

const longDeviceName =
  'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'

// The tabs of the page link to the routes of the personal settings, so the router has to know them.
const Page = defineComponent({
  setup() {
    const router = useRouter()

    router.addRoute({ path: '/personal-setting', children: personalSettingRoutes })
    router.push('/personal-setting/devices')

    return () => h(RouterView)
  },
})

describe('Devices personal settings in the browser', () => {
  // The device with the fingerprint of this browser is the current one.
  beforeEach(() => localStorage.setItem('fingerprint', 'dummy'))

  afterEach(() => localStorage.removeItem('fingerprint'))

  it('keeps the badge of the current device visible when its name is cut off', async () => {
    mockUserCurrentDeviceListQuery({
      userCurrentDeviceList: [
        {
          id: convertToGraphQLId('UserDevice', 1),
          name: longDeviceName,
          fingerprint: 'dummy',
          location: 'United States of America',
          updatedAt: '2024-02-01T12:00:00Z',
        },
      ],
    })

    await mountComponent(Page, {}, { permissions: ['user_preferences.device'] })

    const badge = page.getByText('This device', { exact: true })

    await expect.element(badge).toBeVisible()

    // The cell hides what overflows it.
    const cell = badge.element().closest('td')!

    expect(badge.element().getBoundingClientRect().right).toBeLessThanOrEqual(
      cell.getBoundingClientRect().right,
    )

    await page.getByText(longDeviceName).hover()

    await expect
      .poll(() => document.querySelector('.tooltip:not([style*="display: none"])')?.textContent)
      .toBe(longDeviceName)
  })
})
