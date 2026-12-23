// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { within } from '@testing-library/vue'

import { getTestRouter } from '#tests/support/components/renderComponent.ts'
import { visitView } from '#tests/support/components/visitView.ts'
import { mockPermissions } from '#tests/support/mock-permissions.ts'
import { waitUntil } from '#tests/support/vitest-wrapper.ts'

import type { SettingsQuery } from '#shared/graphql/types.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'
import { GraphQLErrorTypes } from '#shared/types/error.ts'
import { navigateTo } from '#shared/utils/navigation.ts'

import {
  mockSettingUpdateMutation,
  mockSettingUpdateMutationError,
  waitForSettingUpdateMutationCalls,
} from '#desktop/pages/admin/graphql/mutations/settingUpdate.mocks.ts'
import { mockSettingsQuery } from '#desktop/pages/admin/graphql/queries/settings.mocks.ts'
import { getSettingUpdatesSubscriptionHandler } from '#desktop/pages/admin/graphql/subscriptions/settingUpdates.mocks.ts'

vi.mock('#shared/utils/navigation.ts')

type Setting = SettingsQuery['settings'][number]

const setting = (id: number, name: string, title: string, value: unknown, attribute: object) =>
  ({
    __typename: 'Setting',
    id: convertToGraphQLId('Setting', id),
    name,
    area: 'System::Branding',
    title,
    description: null,
    value,
    attributes: [
      {
        __typename: 'ObjectManagerFrontendAttribute',
        name,
        display: title,
        isInternal: false,
        screens: {},
        ...attribute,
      },
    ],
  }) as Setting

const productName = setting(1, 'product_name', 'Product Name', 'Zammad Helpdesk', {
  dataType: 'input',
  dataOption: { type: 'text' },
})

const organization = setting(4, 'organization', 'Organization', 'Zammad Foundation', {
  dataType: 'input',
  dataOption: { type: 'text', null: false },
})

const prettyDateFormat = setting(2, 'pretty_date_format', 'Pretty Date', 'relative', {
  dataType: 'select',
  dataOption: { options: { relative: 'relative', timestamp: 'timestamp' } },
})

const userNameFormat = setting(3, 'user_name_format', 'User Name Format', 'first_last', {
  dataType: 'select',
  dataOption: { options: { first_last: 'Firstname Lastname', last_first: 'Lastname Firstname' } },
})

const productLogo = {
  ...setting(5, 'product_logo', 'Logo', 'logo.png', {}),
  attributes: null,
} as Setting

const selectOption = async (
  view: Awaited<ReturnType<typeof visitView>>,
  label: string,
  option: string,
) => {
  await view.events.click(view.getByRole('combobox', { name: label }))
  await view.events.click(view.getByRole('option', { name: option }))
}

describe('admin settings page', () => {
  beforeEach(() => {
    mockPermissions(['admin.branding'])
  })

  describe('with a typed setting next to a select', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [productName, prettyDateFormat] })
    })

    it('saves the typed setting with its own button', async () => {
      mockSettingUpdateMutation(({ value }) => ({
        settingUpdate: { setting: { id: productName.id, value }, errors: null },
      }))

      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Product Name' })
      const saveButton = within(region).getByRole('button', { name: 'Save' })
      expect(saveButton).toBeDisabled()

      await view.events.clear(within(region).getByRole('textbox', { name: 'Product Name' }))
      await view.events.type(
        within(region).getByRole('textbox', { name: 'Product Name' }),
        'New Helpdesk',
      )

      expect(saveButton).toBeEnabled()

      await view.events.click(saveButton)

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.map((call) => call.variables)).toEqual([
        { name: 'product_name', value: 'New Helpdesk' },
      ])
      expect(
        await view.findByText('The setting "Product Name" has been saved.'),
      ).toBeInTheDocument()
      await vi.waitFor(() => expect(saveButton).toBeDisabled())
    })

    it('saves the typed setting with the Enter key', async () => {
      const view = await visitView('/admin/settings/branding')

      const input = await view.findByRole('textbox', { name: 'Product Name' })

      await view.events.clear(input)
      await view.events.type(input, 'New Helpdesk{Enter}')

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.at(-1)?.variables).toEqual({ name: 'product_name', value: 'New Helpdesk' })
    })

    it('saves the select on change and has no button for it', async () => {
      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Pretty Date' })

      expect(within(region).queryByRole('button', { name: 'Save' })).not.toBeInTheDocument()

      await selectOption(view, 'Pretty Date', 'timestamp')

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.map((call) => call.variables)).toEqual([
        { name: 'pretty_date_format', value: 'timestamp' },
      ])
      expect(await view.findByText('The setting "Pretty Date" has been saved.')).toBeInTheDocument()
    })

    it('locks the typed setting until the save is answered', async () => {
      let releaseSave: () => void = () => {}

      mockSettingUpdateMutation(
        () =>
          new Promise((resolve) => {
            releaseSave = () => resolve({ settingUpdate: { errors: null } })
          }),
      )

      const view = await visitView('/admin/settings/branding')

      const input = await view.findByRole('textbox', { name: 'Product Name' })
      const saveButton = view.getByRole('button', { name: 'Save' })

      await view.events.clear(input)
      await view.events.type(input, 'New Helpdesk')
      await view.events.click(saveButton)

      await waitForSettingUpdateMutationCalls()

      expect(input).toBeDisabled()
      expect(saveButton).toBeDisabled()

      releaseSave()

      expect(
        await view.findByText('The setting "Product Name" has been saved.'),
      ).toBeInTheDocument()
      await vi.waitFor(() => expect(input).toBeEnabled())
      expect(input).toHaveValue('New Helpdesk')
      expect(saveButton).toBeDisabled()
    })
  })

  describe('with a setting of several fields', () => {
    const multiFieldSetting = (dataType: string, dataOption: object) =>
      ({
        ...productName,
        name: 'session_timeout',
        title: 'Session Timeout',
        value: { default: '1', admin: '2' },
        attributes: ['default', 'admin'].map((name) => ({
          __typename: 'ObjectManagerFrontendAttribute',
          name,
          display: name,
          isInternal: false,
          screens: {},
          dataType,
          dataOption,
        })),
      }) as Setting

    it('saves typed fields together with one button', async () => {
      mockSettingsQuery({
        settings: [multiFieldSetting('input', { type: 'text' })],
      })

      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Session Timeout' })

      await view.events.clear(within(region).getByRole('textbox', { name: 'default' }))
      await view.events.type(within(region).getByRole('textbox', { name: 'default' }), '3')
      await view.events.clear(within(region).getByRole('textbox', { name: 'admin' }))
      await view.events.type(within(region).getByRole('textbox', { name: 'admin' }), '4')

      await view.events.click(within(region).getByRole('button', { name: 'Save' }))

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.map((call) => call.variables)).toEqual([
        { name: 'session_timeout', value: { default: '3', admin: '4' } },
      ])
    })

    it('saves selects on change without a button', async () => {
      mockSettingsQuery({
        settings: [multiFieldSetting('select', { options: { 1: '1', 2: '2', 3: '3' } })],
      })

      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Session Timeout' })

      expect(within(region).queryByRole('button', { name: 'Save' })).not.toBeInTheDocument()

      await selectOption(view, 'admin', '3')

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.at(-1)?.variables).toEqual({
        name: 'session_timeout',
        value: { default: '1', admin: '3' },
      })
    })
  })

  describe('with settings which all save on change', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [prettyDateFormat, userNameFormat, productLogo] })
    })

    it('saves a setting as soon as it changes', async () => {
      const view = await visitView('/admin/settings/branding')

      await view.findByRole('combobox', { name: 'Pretty Date' })

      expect(view.queryByRole('button', { name: 'Save' })).not.toBeInTheDocument()

      await selectOption(view, 'Pretty Date', 'timestamp')

      const calls = await waitForSettingUpdateMutationCalls()

      expect(calls.at(-1)?.variables).toEqual({ name: 'pretty_date_format', value: 'timestamp' })
      expect(await view.findByText('The setting "Pretty Date" has been saved.')).toBeInTheDocument()
    })

    it('points to the classic interface for a setting the page cannot edit yet', async () => {
      const view = await visitView('/admin/settings/branding')

      const logo = await view.findByRole('region', { name: 'Logo' })
      const link = within(logo).getByRole('link', { name: 'Open in the classic interface' })

      expect(logo).toHaveTextContent(
        'This setting can only be changed in the classic interface for now.',
      )
      expect(link).toHaveAttribute('href', '/#settings/branding')

      await view.events.click(link)

      expect(navigateTo).toHaveBeenCalledWith('/#settings/branding')
    })

    it('clears the beta switch on the way, which would send the admin straight back', async () => {
      localStorage.setItem('beta-ui-switch', 'true')

      const view = await visitView('/admin/settings/branding')

      await view.events.click(
        await view.findByRole('link', { name: 'Open in the classic interface' }),
      )

      expect(navigateTo).toHaveBeenCalledWith('/#settings/branding')
      expect(localStorage.getItem('beta-ui-switch')).not.toBe('true')
    })
  })

  describe('with an invalid typed setting', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [productName, organization] })
    })

    it('does not save it', async () => {
      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Organization' })

      await view.events.clear(within(region).getByRole('textbox', { name: 'Organization' }))
      await view.events.click(within(region).getByRole('button', { name: 'Save' }))

      expect(await within(region).findByText('This field is required.')).toBeInTheDocument()

      const calls = await waitForSettingUpdateMutationCalls().catch(() => [])

      expect(calls).toHaveLength(0)
    })
  })

  describe('when the server rejects a typed setting', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [productName, organization] })
    })

    it('keeps the rejected change for a retry', async () => {
      mockSettingUpdateMutation({
        settingUpdate: {
          setting: null,
          errors: [{ __typename: 'UserError', message: 'Invalid value', field: null }],
        },
      })

      const view = await visitView('/admin/settings/branding')

      const region = await view.findByRole('region', { name: 'Organization' })
      const input = within(region).getByRole('textbox', { name: 'Organization' })

      await view.events.clear(input)
      await view.events.type(input, 'New Organization')
      await view.events.click(within(region).getByRole('button', { name: 'Save' }))

      expect(
        await view.findByText('The setting "Organization" could not be saved: Invalid value'),
      ).toBeInTheDocument()

      expect(input).toHaveValue('New Organization')
      expect(within(region).getByRole('button', { name: 'Save' })).toBeEnabled()
      expect(view.queryByText('The setting "Organization" has been saved.')).not.toBeInTheDocument()
    })
  })

  describe('when leaving the page with unsaved changes', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [productName, prettyDateFormat, productLogo] })
    })

    const changeProductName = async (view: Awaited<ReturnType<typeof visitView>>) => {
      const input = await view.findByRole('textbox', { name: 'Product Name' })

      await view.events.clear(input)
      await view.events.type(input, 'My draft')

      return input
    }

    it('keeps the draft when the admin stays', async () => {
      const view = await visitView('/admin/settings/branding')
      const input = await changeProductName(view)

      const router = getTestRouter()
      const navigation = router.push('/admin/groups')

      const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
      await view.events.click(within(dialog).getByRole('button', { name: 'Cancel & go back' }))
      await navigation

      expect(router.currentRoute.value.path).toBe('/admin/settings/branding')
      expect(input).toHaveValue('My draft')
    })

    it('keeps the draft when the admin stays instead of opening the classic interface', async () => {
      const view = await visitView('/admin/settings/branding')
      const input = await changeProductName(view)

      await view.events.click(view.getByRole('link', { name: 'Open in the classic interface' }))

      const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
      await view.events.click(within(dialog).getByRole('button', { name: 'Cancel & go back' }))

      expect(navigateTo).not.toHaveBeenCalled()
      expect(input).toHaveValue('My draft')
    })

    it('opens the classic interface after the admin discards the changes', async () => {
      const view = await visitView('/admin/settings/branding')
      await changeProductName(view)

      await view.events.click(view.getByRole('link', { name: 'Open in the classic interface' }))

      const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
      await view.events.click(within(dialog).getByRole('button', { name: 'Discard changes' }))

      await waitUntil(() => vi.mocked(navigateTo).mock.calls.length > 0)
      expect(navigateTo).toHaveBeenCalledWith('/#settings/branding')
    })

    it('leaves after the admin discards the changes', async () => {
      const view = await visitView('/admin/settings/branding')
      await changeProductName(view)

      const router = getTestRouter()
      const navigation = router.push('/admin/groups')

      const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
      await view.events.click(within(dialog).getByRole('button', { name: 'Discard changes' }))
      await navigation

      expect(router.currentRoute.value.path).toBe('/admin/groups')
    })

    describe('through the Administration button, which opens the classic administration', () => {
      it.each([false, true])(
        'keeps the draft and the beta switch when the admin stays (beta switch: %s)',
        async (betaSwitch) => {
          if (betaSwitch) localStorage.setItem('beta-ui-switch', 'true')

          const view = await visitView('/admin/settings/branding')
          const input = await changeProductName(view)

          await view.events.click(view.getByRole('button', { name: 'Administration' }))

          const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
          await view.events.click(within(dialog).getByRole('button', { name: 'Cancel & go back' }))

          expect(navigateTo).not.toHaveBeenCalled()
          expect(input).toHaveValue('My draft')
          expect(getTestRouter().currentRoute.value.path).toBe('/admin/settings/branding')
          expect(localStorage.getItem('beta-ui-switch') === 'true').toBe(betaSwitch)
        },
      )

      it.each([false, true])(
        'opens it after the admin discards the changes (beta switch: %s)',
        async (betaSwitch) => {
          if (betaSwitch) localStorage.setItem('beta-ui-switch', 'true')

          const view = await visitView('/admin/settings/branding')
          await changeProductName(view)

          await view.events.click(view.getByRole('button', { name: 'Administration' }))

          const dialog = await view.findByRole('dialog', { name: 'Unsaved changes' })
          await view.events.click(within(dialog).getByRole('button', { name: 'Discard changes' }))

          await waitUntil(() => vi.mocked(navigateTo).mock.calls.length > 0)
          expect(navigateTo).toHaveBeenCalledWith('/#manage')
          expect(localStorage.getItem('beta-ui-switch')).not.toBe('true')
        },
      )

      it('opens it at once from a page without changes', async () => {
        const view = await visitView('/admin/settings/branding')
        await view.findByRole('textbox', { name: 'Product Name' })

        await view.events.click(view.getByRole('button', { name: 'Administration' }))

        await waitUntil(() => vi.mocked(navigateTo).mock.calls.length > 0)
        expect(navigateTo).toHaveBeenCalledWith('/#manage')
        expect(view.queryByRole('dialog', { name: 'Unsaved changes' })).not.toBeInTheDocument()
      })
    })

    it('leaves a page without changes at once', async () => {
      const view = await visitView('/admin/settings/branding')
      await view.findByRole('textbox', { name: 'Product Name' })

      const router = getTestRouter()
      await router.push('/admin/groups')

      expect(router.currentRoute.value.path).toBe('/admin/groups')
      expect(view.queryByRole('dialog', { name: 'Unsaved changes' })).not.toBeInTheDocument()
    })
  })

  describe('when another admin saves a setting', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [productName, prettyDateFormat] })
    })

    const triggerRemoteUpdate = (updatedSetting: Setting) =>
      getSettingUpdatesSubscriptionHandler().trigger({
        settingUpdates: { __typename: 'SettingUpdatesPayload', setting: updatedSetting },
      })

    it('keeps the draft of a field being edited', async () => {
      const view = await visitView('/admin/settings/branding')

      const input = await view.findByRole('textbox', { name: 'Product Name' })

      await view.events.clear(input)
      await view.events.type(input, 'My draft')

      await triggerRemoteUpdate({ ...productName, value: 'Remote Helpdesk' })

      expect(input).toHaveValue('My draft')
    })

    it('shows the new value in a field not being edited', async () => {
      const view = await visitView('/admin/settings/branding')

      const input = await view.findByRole('textbox', { name: 'Product Name' })

      await triggerRemoteUpdate({ ...productName, value: 'Remote Helpdesk' })

      await waitUntil(() => (input as HTMLInputElement).value === 'Remote Helpdesk')
    })
  })

  describe('when a setting saving on change is changed again', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [prettyDateFormat] })
    })

    it('locks it until the save is answered and saves the next selection', async () => {
      let releaseSave: () => void = () => {}

      mockSettingUpdateMutation(({ value }) =>
        value === 'timestamp'
          ? new Promise((resolve) => {
              releaseSave = () =>
                resolve({
                  settingUpdate: { setting: { id: prettyDateFormat.id, value }, errors: null },
                })
            })
          : { settingUpdate: { setting: { id: prettyDateFormat.id, value }, errors: null } },
      )

      const view = await visitView('/admin/settings/branding')

      await view.findByRole('combobox', { name: 'Pretty Date' })
      await selectOption(view, 'Pretty Date', 'timestamp')

      const calls = await waitForSettingUpdateMutationCalls()
      const combobox = view.getByRole('combobox', { name: 'Pretty Date' })

      await vi.waitFor(() => expect(combobox).toBeDisabled())

      releaseSave()

      await vi.waitFor(() => expect(combobox).toBeEnabled())

      await selectOption(view, 'Pretty Date', 'relative')

      await waitUntil(() => calls.length === 2)
      expect(calls.map((call) => call.variables.value)).toEqual(['timestamp', 'relative'])
      await waitUntil(() => combobox.textContent?.includes('relative'))

      const router = getTestRouter()
      await router.push('/admin/groups')

      expect(router.currentRoute.value.path).toBe('/admin/groups')
      expect(view.queryByRole('dialog', { name: 'Unsaved changes' })).not.toBeInTheDocument()
    })
  })

  describe('when saving on change fails', () => {
    beforeEach(() => {
      mockSettingsQuery({ settings: [prettyDateFormat, userNameFormat] })
    })

    it('shows the saved value again and allows a retry', async () => {
      mockSettingUpdateMutationError('Not allowed', { type: GraphQLErrorTypes.Forbidden })

      const view = await visitView('/admin/settings/branding')

      await selectOption(view, 'Pretty Date', 'timestamp')

      expect(
        await view.findByText('The setting "Pretty Date" could not be saved.'),
      ).toBeInTheDocument()

      const combobox = view.getByRole('combobox', { name: 'Pretty Date' })
      await waitUntil(() => combobox.textContent?.includes('relative'))

      // The mocked error answers every request of this test, so the retry only counts the requests.
      const calls = await waitForSettingUpdateMutationCalls()
      const requestCount = calls.length

      await selectOption(view, 'Pretty Date', 'timestamp')

      await waitUntil(() => calls.length === requestCount + 1)
      expect(calls.at(-1)?.variables).toEqual({ name: 'pretty_date_format', value: 'timestamp' })
    })
  })

  describe('when loading the settings fails', () => {
    const settingsFor =
      (failing: 'all' | 'area' | 'both') => (variables: { area?: string | null }) => {
        const fails = failing === 'both' || (failing === 'area') === Boolean(variables.area)

        return fails ? Promise.reject(new Error('Loading failed')) : { settings: [productName] }
      }

    it('reports the failure when both requests fail', async () => {
      mockSettingsQuery(settingsFor('both'))

      const view = await visitView('/admin/settings/branding')

      expect(await view.findByText('Loading failed, please try again later.')).toBeInTheDocument()
    })

    it('shows the settings when only the request of all settings fails', async () => {
      mockSettingsQuery(settingsFor('all'))

      const view = await visitView('/admin/settings/branding')

      expect(await view.findByRole('textbox', { name: 'Product Name' })).toBeInTheDocument()
    })

    it('shows the settings when only the request of the area fails', async () => {
      mockSettingsQuery(settingsFor('area'))

      const view = await visitView('/admin/settings/branding')

      expect(await view.findByRole('textbox', { name: 'Product Name' })).toBeInTheDocument()
    })
  })
})
