<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { useRoute, useRouter } from 'vue-router'

import {
  NotificationTypes,
  useNotifications,
} from '#shared/components/CommonNotifications/index.ts'
import Form from '#shared/components/Form/Form.vue'
import type { FormSubmitData } from '#shared/components/Form/types.ts'
import { useForm } from '#shared/components/Form/useForm.ts'
import { ErrorRouteType, redirectErrorRoute } from '#shared/router/error.ts'
import { MutationHandler, QueryHandler } from '#shared/server/apollo/handler/index.ts'
import { useSessionStore } from '#shared/stores/session.ts'
import { ErrorStatusCodes } from '#shared/types/error.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import { useDialog } from '#desktop/components/CommonDialog/useDialog.ts'
import LayoutContent from '#desktop/components/layout/LayoutContent.vue'

import { useCheckChangePassword } from '../composables/permission/useCheckChangePassword.ts'
import { useCheckTokenAccess } from '../composables/permission/useCheckTokenAccess.ts'
import { useBreadcrumb } from '../composables/useBreadcrumb.ts'
import { usePersonalSettingTabs } from '../composables/usePersonalSettingTabs.ts'
import { useUserCurrentChangePasswordMutation } from '../graphql/mutations/userCurrentChangePassword.api.ts'
import { useUserCurrentOtherSessionTerminateMutation } from '../graphql/mutations/userCurrentOtherSessionTerminate.api.ts'
import { useUserCurrentAccessTokenExistsLazyQuery } from '../graphql/queries/userCurrentAccessTokenExists.api.ts'
import { useUserCurrentOtherSessionListLazyQuery } from '../graphql/queries/userCurrentOtherSessionList.api.ts'

import type { ChangePasswordFormData } from '../types/change-password.ts'

defineOptions({
  beforeRouteEnter() {
    const { canChangePassword } = useCheckChangePassword()

    if (!canChangePassword.value)
      return redirectErrorRoute({
        type: ErrorRouteType.AuthenticatedError,
        title: __('Forbidden'),
        message: __('Password change has been disabled by the administrator.'),
        statusCode: ErrorStatusCodes.Forbidden,
      })

    return true
  },
})

const { form, isDisabled } = useForm()

const schema = [
  {
    isLayout: true,
    element: 'div',
    attrs: {
      class: '@container grid grid-cols-2 gap-2.5',
    },
    children: [
      {
        name: 'current_password',
        label: __('Current password'),
        type: 'password',
        outerClass: 'col-span-full',
        props: {
          maxLength: 1001,
          autocomplete: 'current-password',
        },
        required: true,
      },
      {
        name: 'new_password',
        label: __('New password'),
        type: 'password',
        outerClass: 'col-span-full @md:col-span-1',
        props: {
          maxLength: 1001,
          autocomplete: 'new-password',
        },
        required: true,
      },
      {
        name: 'new_password_confirm',
        label: __('Confirm new password'),
        type: 'password',
        outerClass: 'col-span-full @md:col-span-1',
        validation: 'confirm',
        props: {
          maxLength: 1001,
          autocomplete: 'new-password',
        },
        required: true,
      },
    ],
  },
]

const { breadcrumbItems } = useBreadcrumb()

const { notify } = useNotifications()

const changePasswordMutation = new MutationHandler(useUserCurrentChangePasswordMutation(), {
  errorNotificationMessage: __('Password could not be changed.'),
})

const otherSessionTerminateMutation = new MutationHandler(
  useUserCurrentOtherSessionTerminateMutation(),
  {
    errorNotificationMessage: __('Signing out everywhere else failed.'),
  },
)

const { hasPermission } = useSessionStore()

const { canUseAccessToken } = useCheckTokenAccess()

const otherSessionListQuery = new QueryHandler(
  useUserCurrentOtherSessionListLazyQuery({ fetchPolicy: 'no-cache' }),
)

const accessTokenExistsQuery = new QueryHandler(
  useUserCurrentAccessTokenExistsLazyQuery({ fetchPolicy: 'no-cache' }),
)

const passwordChangeDialog = useDialog({
  name: 'password-change',
  component: () => import('../components/PersonalSettingPasswordChangeDialog.vue'),
})

// null stands for a list that could not be loaded, which the dialog asks about without showing it.
const loadOtherSessions = async () => {
  if (!hasPermission('user_preferences.device')) return null

  const { data } = await otherSessionListQuery.query()
  return data?.userCurrentOtherSessionList ?? null
}

// Asked without the permission to manage tokens, since their owner may have lost it and kept them.
const mayHaveAccessTokens = async () => {
  if (!canUseAccessToken.value) return false

  const { data } = await accessTokenExistsQuery.query()

  // A failed lookup counts as well: a hint too many does less harm than a missing one.
  return data?.userCurrentAccessTokenExists ?? true
}

const terminateOtherSessions = () =>
  otherSessionTerminateMutation.send().then((data) => {
    if (!data?.userCurrentOtherSessionTerminate?.success) return

    notify({
      id: 'other-sessions-terminated',
      type: NotificationTypes.Success,
      message: __('You are signed out everywhere else.'),
    })
  })

const router = useRouter()
const pagePath = useRoute().path

const offerToTerminateOtherSessions = async () => {
  const [sessions, showTokenHint] = await Promise.all([loadOtherSessions(), mayHaveAccessTokens()])

  // The lookups take a moment: whoever left the page meanwhile must not be asked on another one.
  if (router.currentRoute.value.path !== pagePath) return

  // A list that could not be loaded may hold something as well.
  const canTerminate = sessions?.length !== 0
  if (!canTerminate && !showTokenHint) return

  passwordChangeDialog.open({
    sessions,
    showTokenHint,
    canManageAccessTokens: hasPermission('user_preferences.access_token'),
    canTerminate,
    onClose: (terminate: boolean) => {
      if (terminate) terminateOtherSessions()
    },
  })
}

const submitForm = (formData: FormSubmitData<ChangePasswordFormData>) =>
  changePasswordMutation
    .send({
      currentPassword: formData.current_password as string,
      newPassword: formData.new_password as string,
    })
    .then((data) => {
      if (!data?.userCurrentChangePassword?.success) return

      notify({
        id: 'password-changed',
        type: NotificationTypes.Success,
        message: __('Password changed successfully.'),
      })

      offerToTerminateOtherSessions()
    })

const { tabs, activeTab } = usePersonalSettingTabs()
</script>

<template>
  <LayoutContent
    :active-tab="activeTab"
    :tabs="tabs"
    :breadcrumb-items="breadcrumbItems"
    :help-text="$t('Enter your current password, insert a new one and confirm it.')"
    width="narrow"
  >
    <div class="mb-4">
      <Form
        ref="form"
        :schema="schema"
        clear-values-after-submit
        @submit="submitForm($event as FormSubmitData<ChangePasswordFormData>)"
      >
        <template #after-fields>
          <div class="mt-5 flex items-center justify-end gap-2">
            <CommonButton variant="submit" type="submit" size="medium" :disabled="isDisabled">
              {{ $t('Change password') }}
            </CommonButton>
          </div>
        </template>
      </Form>
    </div>
  </LayoutContent>
</template>
