// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor } from '@testing-library/vue'
import { ref } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { mockUserCurrent } from '#tests/support/mock-userCurrent.ts'

import { enableKeyboardShortcutHints } from '#shared/composables/useKeyboardShortcut/__tests__/support/enableKeyboardShortcutHints.ts'

import { SidebarName } from '#desktop/components/layout/types.ts'
import { useSidebarDisplay } from '#desktop/components/layout/useSidebarDisplay.ts'

import LeftSidebarFooterMenu from '../LeftSidebarFooterMenu.vue'

const isSmallScreen = ref(false)

vi.mock('#desktop/composables/responsiveness/useAppBreakpoints.ts', () => ({
  useAppBreakpoints: () => ({
    isSmallScreen,
    isSmallestScreen: ref(false),
  }),
}))

describe('layout sidebar footer menu', () => {
  beforeEach(() => {
    mockUserCurrent({
      lastname: 'Doe',
      firstname: 'John',
    })
    useSidebarDisplay(SidebarName.Primary).toggleSidebar(false)
    isSmallScreen.value = false
  })

  it('renders user avatar', async () => {
    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      form: true,
      store: true,
    })

    expect(view.getByText('JD')).toBeInTheDocument()

    const avatar = view.getByTestId('common-avatar')
    expect(avatar).toHaveClass('size-normal')
  })

  it('renders small user avatar in collapsed mode', async () => {
    useSidebarDisplay(SidebarName.Primary).toggleSidebar(true)

    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
    })

    expect(view.getByText('JD')).toBeInTheDocument()

    const avatar = view.getByTestId('common-avatar')
    expect(avatar).toHaveClass('size-small')
  })

  it('toggles the user menu with the u key', async () => {
    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      store: true,
    })

    await view.events.keyboard('u')

    expect(await view.findByRole('menuitem', { name: 'Sign out' })).toBeInTheDocument()

    await view.events.keyboard('u')

    await waitFor(() =>
      expect(view.queryByRole('menuitem', { name: 'Sign out' })).not.toBeInTheDocument(),
    )
  })

  it('renders the inline collapse button on smaller screens', async () => {
    isSmallScreen.value = true
    useSidebarDisplay(SidebarName.Primary).toggleSidebar(true)

    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      form: true,
    })

    const collapseButton = view.getByLabelText('Expand sidebar')

    expect(collapseButton.parentElement).toHaveClass('order-last')
    expect(collapseButton.parentElement).not.toHaveClass('absolute')

    isSmallScreen.value = false
  })

  it('renders the beta UI switch (if enabled)', async () => {
    mockApplicationConfig({
      ui_desktop_beta_switch: true,
    })

    mockUserCurrent({
      hasBetaUiSwitchAvailable: true,
    })

    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      form: true,
    })

    expect(view.getByText('BETA UI')).toBeInTheDocument()
  })

  it('has no feedback link when the user is not in BETA program', async () => {
    mockApplicationConfig({
      ui_desktop_beta_switch: true,
    })

    mockUserCurrent({
      hasBetaUiSwitchAvailable: true,
    })

    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      form: true,
      dialog: true,
    })

    expect(view.queryByText('Feedback')).not.toBeInTheDocument()
  })

  it('opens manual feedback dialog', async () => {
    mockApplicationConfig({
      ui_desktop_beta_switch: true,
    })

    mockUserCurrent({
      hasBetaUiSwitchAvailable: true,
    })

    localStorage.setItem('beta-ui-switch', 'true')

    const view = renderComponent(LeftSidebarFooterMenu, {
      router: true,
      form: true,
      dialog: true,
    })

    const feedbackLink = view.getByText('Feedback')

    await view.events.click(feedbackLink)

    const feedbackDialog = await view.findByRole('dialog', { name: 'Send feedback on the BETA UI' })

    expect(feedbackDialog).toBeVisible()

    localStorage.removeItem('beta-ui-switch')
  })

  describe('keyboard shortcuts of the user menu', () => {
    beforeEach(async () => {
      await enableKeyboardShortcutHints()
      mockPermissions(['ticket.agent', 'user_preferences.appearance'])
    })

    it('names the shortcut of the user menu on the avatar button', () => {
      const view = renderComponent(LeftSidebarFooterMenu, { router: true, store: true })

      expect(view.getByRole('button', { name: 'User menu' })).toHaveAttribute(
        'aria-keyshortcuts',
        'U',
      )
    })

    it('names and shows the shortcuts of "Sign out" and "Appearance"', async () => {
      const view = renderComponent(LeftSidebarFooterMenu, { router: true, store: true })

      await view.events.click(view.getByRole('button', { name: 'User menu' }))

      const signOut = await view.findByRole('link', { name: 'Sign out' })

      expect(signOut).toHaveAttribute('aria-keyshortcuts', 'Shift+L')
      expect(Array.from(signOut.querySelectorAll('kbd'), (key) => key.textContent)).toEqual([
        'Shift',
        'L',
      ])

      expect(view.getByRole('button', { name: 'Appearance' })).toHaveAttribute(
        'aria-keyshortcuts',
        'D',
      )
      expect(view.getByText('D', { selector: 'kbd' })).toBeInTheDocument()
    })
  })
})
