// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor } from '@testing-library/vue'

import { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'

// What a visit of the page left in the session storage, e.g. before the admin reloaded the app.
const rememberPage = (path: string, userId = '123') =>
  sessionStorage.setItem(`admin-last-visited-path-${userId}`, path)

describe('admin landing page', () => {
  beforeEach(() => {
    sessionStorage.clear()
  })

  it('opens the first page of the sidebar the admin may open', async () => {
    mockPermissions(['admin.group', 'admin.branding'])

    await visitView('/admin')

    await waitFor(() => expect(getTestRouter().currentRoute.value.path).toBe('/admin/groups'))
  })

  it('opens the branding page for an admin allowed only that', async () => {
    mockPermissions(['admin.branding'])

    await visitView('/admin')

    await waitFor(() =>
      expect(getTestRouter().currentRoute.value.path).toBe('/admin/settings/branding'),
    )
  })

  it('opens the text modules for an admin allowed only those', async () => {
    mockPermissions(['admin.text_module'])

    await visitView('/admin')

    await waitFor(() => expect(getTestRouter().currentRoute.value.path).toBe('/admin/text-modules'))
  })

  it('opens the last visited page again', async () => {
    mockPermissions(['admin.group', 'admin.text_module'])
    rememberPage('/admin/text-modules')

    await visitView('/admin')

    await waitFor(() => expect(getTestRouter().currentRoute.value.path).toBe('/admin/text-modules'))
  })

  it('remembers a visited page across a reload', async () => {
    mockPermissions(['admin.group', 'admin.branding'])

    await visitView('/admin/settings/branding')

    expect(sessionStorage.getItem('admin-last-visited-path-123')).toBe('/admin/settings/branding')
  })

  it('remembers a page visited by its classic address by its own address', async () => {
    mockPermissions(['admin.group', 'admin.text_module'])

    await visitView('/manage/text_modules')

    expect(sessionStorage.getItem('admin-last-visited-path-123')).toBe('/admin/text-modules')
  })

  it('does not open the last visited page of another user', async () => {
    mockPermissions(['admin.group', 'admin.text_module'])
    rememberPage('/admin/text-modules', '456')

    await visitView('/admin')

    await waitFor(() => expect(getTestRouter().currentRoute.value.path).toBe('/admin/groups'))
  })

  it('skips a last visited page the admin may no longer open', async () => {
    mockPermissions(['admin.branding'])
    rememberPage('/admin/groups')

    await visitView('/admin')

    await waitFor(() =>
      expect(getTestRouter().currentRoute.value.path).toBe('/admin/settings/branding'),
    )
  })

  it('points to the classic interface when no page is part of the new one yet', async () => {
    mockPermissions(['admin.channel_email'])

    const view = await visitView('/admin')

    expect(await view.findByText('Not available in the new interface yet')).toBeInTheDocument()
    expect(view.getByRole('button', { name: 'Open administration' })).toBeInTheDocument()
    expect(getTestRouter().currentRoute.value.path).toBe('/admin')
  })
})
