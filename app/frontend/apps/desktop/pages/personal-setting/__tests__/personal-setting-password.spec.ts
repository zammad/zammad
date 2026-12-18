// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { queryByRole, within } from '@testing-library/vue'

import { getGraphQLMockCalls } from '#tests/graphql/builders/mocks.ts'
import {
  getTestRouter,
  type ExtendedRenderResult,
} from '#tests/support/components/renderComponent.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { mockUserCurrent } from '#tests/support/mock-userCurrent.ts'
import { waitFor } from '#tests/support/vitest-wrapper.ts'

import { GraphQLErrorTypes } from '#shared/types/error.ts'

import { mockUserCurrentChangePasswordMutation } from '../graphql/mutations/userCurrentChangePassword.mocks.ts'
import { UserCurrentOtherSessionTerminateDocument } from '../graphql/mutations/userCurrentOtherSessionTerminate.api.ts'
import { mockUserCurrentOtherSessionTerminateMutation } from '../graphql/mutations/userCurrentOtherSessionTerminate.mocks.ts'
import {
  mockUserCurrentAccessTokenExistsQuery,
  mockUserCurrentAccessTokenExistsQueryError,
  waitForUserCurrentAccessTokenExistsQueryCalls,
} from '../graphql/queries/userCurrentAccessTokenExists.mocks.ts'
import {
  mockUserCurrentOtherSessionListQuery,
  mockUserCurrentOtherSessionListQueryError,
  waitForUserCurrentOtherSessionListQueryCalls,
} from '../graphql/queries/userCurrentOtherSessionList.mocks.ts'

const question = 'Do you want to sign out everywhere else as well?'
const tokenHint =
  'Your personal access tokens are not affected. If you are in doubt about them, delete them under Token access.'
const tokenHintWithoutManagement =
  'Your personal access tokens are not affected. If you are in doubt about them, contact your administrator.'

const changePassword = async (
  view: ExtendedRenderResult,
  currentPassword: string,
  newPassword: string,
  newPasswordConfirm?: string,
) => {
  await view.events.type(await view.findByLabelText('Current password'), currentPassword)
  await view.events.type(await view.findByLabelText('New password'), newPassword)
  await view.events.type(
    await view.findByLabelText('Confirm new password'),
    newPasswordConfirm || newPassword,
  )
  await view.events.click(view.getByRole('button', { name: 'Change password' }))
}

const findDialog = (view: ExtendedRenderResult) =>
  view.findByRole('dialog', { name: 'Password changed' })

describe('password personal settings', () => {
  beforeEach(() => {
    mockUserCurrent({
      firstname: 'John',
      lastname: 'Doe',
    })

    mockPermissions(['user_preferences.password'])

    mockApplicationConfig({
      user_show_password_login: true,
    })

    mockUserCurrentChangePasswordMutation({
      userCurrentChangePassword: {
        success: true,
        errors: null,
      },
    })

    mockUserCurrentOtherSessionTerminateMutation({
      userCurrentOtherSessionTerminate: {
        success: true,
        errors: null,
      },
    })
  })

  it('redirects to the error page when password login is disabled', async () => {
    mockApplicationConfig({
      user_show_password_login: false,
    })

    const view = await visitView('/personal-setting/password')

    await waitFor(() => {
      expect(view, 'correctly redirects to error page').toHaveCurrentUrl('/error-tab')
    })
  })

  it('shows the form to change the password', async () => {
    const view = await visitView('/personal-setting/password')

    expect(view.getByText('Current password')).toBeInTheDocument()
    expect(view.getByText('New password')).toBeInTheDocument()
    expect(view.getByText('Confirm new password')).toBeInTheDocument()

    expect(view.getByRole('button', { name: 'Change password' })).toBeInTheDocument()
  })

  it('shows the section of the page as non-interactive breadcrumb', async () => {
    const view = await visitView('/personal-setting/password')

    const breadcrumb = view.getByRole('navigation', { name: 'Breadcrumb navigation' })

    expect(breadcrumb).toHaveTextContent('Security')
    expect(view.getByRole('heading', { level: 1, name: 'Password' })).toBeInTheDocument()

    // The section is contextual information only, so it must not be a link.
    expect(queryByRole(breadcrumb, 'link', { name: 'Security' })).not.toBeInTheDocument()
  })

  it('shows an error message and asks nothing when e.g. current password is incorrect', async () => {
    mockUserCurrentChangePasswordMutation({
      userCurrentChangePassword: {
        success: false,
        errors: [
          {
            message: 'The current password you provided is incorrect.',
            field: 'current_password',
          },
        ],
      },
    })

    const view = await visitView('/personal-setting/password')

    await changePassword(view, 'wrong-password', 'new-password')

    expect(
      await view.findByText('The current password you provided is incorrect.'),
    ).toBeInTheDocument()

    expect(view.queryByRole('dialog')).not.toBeInTheDocument()
  })

  it('shows an error message when new password and confirmation do not match', async () => {
    const view = await visitView('/personal-setting/password')

    await changePassword(view, 'old-password', 'new-password', 'wrong-password')

    expect(
      await view.findByText("This field doesn't correspond to the expected value."),
    ).toBeInTheDocument()
  })

  it('changes the password right away and signs out everywhere else once asked to', async () => {
    const view = await visitView('/personal-setting/password')

    await changePassword(view, 'old-password', 'new-password')

    expect(await view.findByText('Password changed successfully.')).toBeInTheDocument()

    const dialog = await findDialog(view)

    expect(dialog).toHaveTextContent(question)
    expect(within(dialog).queryByRole('table')).not.toBeInTheDocument()

    await view.events.click(
      within(dialog).getByRole('button', { name: 'Sign out everywhere else' }),
    )

    expect(await view.findByText('You are signed out everywhere else.')).toBeInTheDocument()
    expect(getGraphQLMockCalls(UserCurrentOtherSessionTerminateDocument)).toHaveLength(1)
  })

  // Closing reports neither "action" nor "cancel", and must not count as the action.
  it.each(['Stay signed in', 'Close dialog'])(
    'keeps the other sessions when "%s" is clicked',
    async (buttonName) => {
      const view = await visitView('/personal-setting/password')

      await changePassword(view, 'old-password', 'new-password')

      const dialog = await findDialog(view)

      await view.events.click(within(dialog).getByRole('button', { name: buttonName }))

      await waitFor(() => {
        expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      })

      expect(getGraphQLMockCalls(UserCurrentOtherSessionTerminateDocument)).toHaveLength(0)
    },
  )

  describe('with the permission to see the own devices', () => {
    beforeEach(() => {
      mockPermissions(['user_preferences.password', 'user_preferences.device'])
    })

    it('lists the other sessions', async () => {
      mockUserCurrentOtherSessionListQuery({
        userCurrentOtherSessionList: [
          {
            lastActiveAt: '2026-11-30T10:00:00Z',
            browser: 'Firefox',
            os: 'Mac',
            location: 'Germany, Berlin',
          },
          {
            lastActiveAt: '2026-11-29T10:00:00Z',
            browser: null,
            os: null,
            location: null,
          },
        ],
      })

      const view = await visitView('/personal-setting/password')

      await changePassword(view, 'old-password', 'new-password')

      const dialog = await findDialog(view)

      expect(dialog).toHaveTextContent(question)
      expect(dialog).not.toHaveTextContent(tokenHint)

      const rows = within(
        within(dialog).getByRole('table', { name: 'Other sessions' }),
      ).getAllByRole('row')

      // The header row comes first.
      expect(rows).toHaveLength(3)
      expect(rows[1]).toHaveTextContent('Mac, Firefox')
      expect(rows[1]).toHaveTextContent('Germany, Berlin')
      expect(within(rows[2]).getAllByText('Unknown')).toHaveLength(2)
    })

    it('asks nothing when there is no other session', async () => {
      mockUserCurrentOtherSessionListQuery({ userCurrentOtherSessionList: [] })

      const view = await visitView('/personal-setting/password')

      await changePassword(view, 'old-password', 'new-password')

      expect(await view.findByText('Password changed successfully.')).toBeInTheDocument()
      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    it('still asks when the sessions cannot be loaded', async () => {
      mockUserCurrentOtherSessionListQueryError('Something went wrong', {
        type: GraphQLErrorTypes.UnknownError,
      })

      const view = await visitView('/personal-setting/password')

      await changePassword(view, 'old-password', 'new-password')

      const dialog = await findDialog(view)

      expect(dialog).toHaveTextContent(question)
      expect(within(dialog).queryByRole('table')).not.toBeInTheDocument()
    })

    it('asks nothing on another page when the page was left during the lookup', async () => {
      let failLookup: (error: Error) => void

      mockUserCurrentOtherSessionListQuery(
        () =>
          new Promise((_resolve, reject) => {
            failLookup = reject
          }),
      )

      const view = await visitView('/personal-setting/password')

      await changePassword(view, 'old-password', 'new-password')

      await waitForUserCurrentOtherSessionListQueryCalls()

      await getTestRouter().push('/personal-setting/appearance')

      failLookup!(new Error('Network down'))

      // The lookup has failed for sure once the router is asked again.
      await getTestRouter().push('/personal-setting/locale')

      expect(view.queryByRole('dialog')).not.toBeInTheDocument()
    })

    describe('with a personal access token', () => {
      beforeEach(() => {
        mockPermissions([
          'user_preferences.password',
          'user_preferences.device',
          'user_preferences.access_token',
        ])

        mockApplicationConfig({
          user_show_password_login: true,
          api_token_access: true,
        })

        mockUserCurrentAccessTokenExistsQuery({ userCurrentAccessTokenExists: true })
      })

      it('shows the token hint when the tokens cannot be loaded', async () => {
        mockUserCurrentOtherSessionListQuery({ userCurrentOtherSessionList: [] })
        mockUserCurrentAccessTokenExistsQueryError('Something went wrong', {
          type: GraphQLErrorTypes.UnknownError,
        })

        const view = await visitView('/personal-setting/password')

        await changePassword(view, 'old-password', 'new-password')

        expect(await findDialog(view)).toHaveTextContent(tokenHint)
      })

      it('shows the token hint alone when there is no other session', async () => {
        mockUserCurrentOtherSessionListQuery({ userCurrentOtherSessionList: [] })

        const view = await visitView('/personal-setting/password')

        await changePassword(view, 'old-password', 'new-password')

        const dialog = await findDialog(view)

        expect(dialog).toHaveTextContent(tokenHint)
        expect(dialog).not.toHaveTextContent(question)
        expect(within(dialog).queryByRole('table')).not.toBeInTheDocument()
        expect(
          within(dialog).queryByRole('button', { name: 'Stay signed in' }),
        ).not.toBeInTheDocument()

        await view.events.click(within(dialog).getByRole('button', { name: 'OK' }))

        await waitFor(() => {
          expect(view.queryByRole('dialog')).not.toBeInTheDocument()
        })

        expect(getGraphQLMockCalls(UserCurrentOtherSessionTerminateDocument)).toHaveLength(0)
      })

      it('shows the token hint below the list of sessions', async () => {
        mockUserCurrentOtherSessionListQuery({
          userCurrentOtherSessionList: [
            {
              lastActiveAt: '2026-11-30T10:00:00Z',
              browser: 'Firefox',
              os: 'Mac',
              location: null,
            },
          ],
        })

        const view = await visitView('/personal-setting/password')

        await changePassword(view, 'old-password', 'new-password')

        const dialog = await findDialog(view)

        expect(dialog).toHaveTextContent(question)
        expect(dialog).toHaveTextContent(tokenHint)
      })

      it('asks nothing when there is neither another session nor a token', async () => {
        mockUserCurrentAccessTokenExistsQuery({ userCurrentAccessTokenExists: false })
        mockUserCurrentOtherSessionListQuery({ userCurrentOtherSessionList: [] })

        const view = await visitView('/personal-setting/password')

        await changePassword(view, 'old-password', 'new-password')

        await waitForUserCurrentOtherSessionListQueryCalls()
        await waitForUserCurrentAccessTokenExistsQueryCalls()

        expect(view.queryByRole('dialog')).not.toBeInTheDocument()
      })

      it('shows the token hint directing to an administrator without the permission to manage tokens', async () => {
        mockPermissions(['user_preferences.password', 'user_preferences.device'])
        mockUserCurrentOtherSessionListQuery({ userCurrentOtherSessionList: [] })

        const view = await visitView('/personal-setting/password')

        await changePassword(view, 'old-password', 'new-password')

        const dialog = await findDialog(view)

        expect(dialog).toHaveTextContent(tokenHintWithoutManagement)
        expect(dialog).not.toHaveTextContent(tokenHint)
      })
    })
  })
})
