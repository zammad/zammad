<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->
<script setup lang="ts">
import { pick, uniqBy } from 'lodash-es'
import { markRaw } from 'vue'

import type { SelectValue } from '#shared/components/CommonSelect/types.ts'
import type { AutoCompleteOption } from '#shared/components/Form/fields/FieldAutocomplete/types.ts'
import { AutocompleteSearchGenericDocument } from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/generic.api.ts'
import {
  AutocompleteSearchOrganizationMembersDocument,
  useAutocompleteSearchOrganizationMembersLazyQuery,
} from '#shared/components/Form/fields/FieldCustomer/graphql/queries/autocompleteSearch/organizationMembers.api.ts'
import type { AutoCompleteCustomerGenericOption } from '#shared/components/Form/fields/FieldCustomer/types.ts'
import {
  emailFilterValueValidator,
  formattedPhoneFilterValueValidator,
} from '#shared/components/Form/fields/FieldRecipient/features/filterValueValidators.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import type {
  AutocompleteSearchOrganizationMemberFragment,
  AutocompleteSearchOrganizationMembersQuery,
  AutocompleteSearchOrganizationMembersQueryVariables,
  User,
} from '#shared/graphql/types.ts'
import { getApolloClient } from '#shared/server/apollo/client.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import type { ObjectLike } from '#shared/types/utils.ts'
import { normalizeEdges } from '#shared/utils/helpers.ts'

import FieldAutoCompleteInput from '../FieldAutoComplete/FieldAutoCompleteInput.vue'
import { useAddUnknownValueAction } from '../FieldAutoComplete/useAddUnknownValueAction.ts'
import { useAutoCompleteChildPage } from '../FieldAutoComplete/useAutoCompleteChildPage.ts'

import FieldCustomerOptionIcon from './FieldCustomerOptionIcon.vue'

import type { AutoCompleteProps, LoadedChildOptions } from '../FieldAutoComplete/types.ts'
import type { MemberConnection, MemberOrganization } from './types.ts'

interface Props {
  context: FormFieldContext<
    AutoCompleteProps & {
      options?: AutoCompleteCustomerGenericOption[]
      // Let the user add a typed-in email address or phone number as a new
      // customer option. Off by default — opt in only where the value becomes
      // a new customer user on submit (e.g. ticket create).
      allowUnknownEmail?: boolean
      allowUnknownPhone?: boolean
    }
  >
}

const props = defineProps<Props>()

const buildEntityOption = (entity: User) => {
  return {
    value: entity.internalId,
    label: entity.fullname || entity.phone || entity.login,
    heading: entity.organization?.name,
    user: entity,
  }
}

// Setup-time read: the opt-ins are supplied by the form schema and don't
// change for the lifetime of the field, so we read them once and branch
// wiring statically rather than per-render.
const allowUnknownEmail = props.context.allowUnknownEmail ?? false
const allowUnknownPhone = props.context.allowUnknownPhone ?? false

const isUnknownEmail = (filter: string) => allowUnknownEmail && emailFilterValueValidator(filter)
const isUnknownPhone = (filter: string) =>
  allowUnknownPhone && formattedPhoneFilterValueValidator(filter)

const { actions, onSearchInteractionUpdate, onKeydownFilterInput } =
  allowUnknownEmail || allowUnknownPhone
    ? useAddUnknownValueAction(
        (filter) =>
          isUnknownPhone(filter) ? __('add new phone number') : __('add new email address'),
        (filter) => isUnknownEmail(filter) || isUnknownPhone(filter),
      )
    : { actions: undefined, onSearchInteractionUpdate: undefined, onKeydownFilterInput: undefined }

const emptyInitialLabelText = () => {
  if (allowUnknownEmail && allowUnknownPhone)
    return __('Start typing to search or enter an email address or phone number…')
  if (allowUnknownEmail) return __('Start typing to search or enter an email address…')
  if (allowUnknownPhone) return __('Start typing to search or enter a phone number…')

  return __('Start typing to search…')
}

const MEMBERS_PAGE_SIZE = 25

// Opening an organization again shows and refreshes at most this many of the members loaded before,
//   further ones load page by page again. The schema's query complexity limit would reject a refresh
//   of all of them from about 550 members on, and each one shown is an option in the list.
const MEMBERS_REFRESH_LIMIT = 100

const MEMBER_ORGANIZATION_FIELDS: (keyof MemberOrganization)[] = [
  'id',
  'internalId',
  'name',
  'active',
]

const buildMemberOption = (
  member: AutocompleteSearchOrganizationMemberFragment,
  organization: MemberOrganization,
) =>
  ({
    value: member.internalId,
    label: member.fullname ?? member.phone ?? member.login,
    heading: organization.name,
    object: {
      ...member,
      __typename: 'User',

      // Include the current organization only, so the organization field can be automatically pre-filled.
      //   This can potentially be a secondary organization of the user, depending on the current navigation.
      organization: {
        __typename: 'Organization',
        ...pick(organization, MEMBER_ORGANIZATION_FIELDS),
      },
    },
  }) as AutoCompleteOption

const buildMemberPage = (
  allMembers: Maybe<MemberConnection> | undefined,
  organization: MemberOrganization,
): LoadedChildOptions => ({
  // Members which joined or left between two pages can shift the next page by a few entries.
  options: uniqBy(
    normalizeEdges(allMembers).array.map((member) => buildMemberOption(member, organization)),
    'value',
  ),
  nextCursor: (allMembers?.pageInfo.hasNextPage && allMembers.pageInfo.endCursor) || undefined,
})

const organizationMembersQuery = new QueryHandler(
  useAutocompleteSearchOrganizationMembersLazyQuery({
    variables: { organizationId: '', first: MEMBERS_PAGE_SIZE },
  }),
)

const loadMembers = async (organization: MemberOrganization, first: number, after?: string) => {
  const { data } = await organizationMembersQuery.query({
    variables: { organizationId: organization.id, first, after },
    // The cache answers with all members loaded so far whatever the cursor is.
    fetchPolicy: 'network-only',
  })

  const allMembers = data?.organization?.allMembers
  if (!allMembers) return

  return buildMemberPage(allMembers, organization)
}

const readCachedMembers = (organization: MemberOrganization) =>
  getApolloClient().readQuery<
    AutocompleteSearchOrganizationMembersQuery,
    AutocompleteSearchOrganizationMembersQueryVariables
  >({
    query: AutocompleteSearchOrganizationMembersDocument,
    variables: { organizationId: organization.id, first: MEMBERS_PAGE_SIZE },
  })?.organization?.allMembers

const firstCachedMembers = (cachedMembers: MemberConnection): MemberConnection => {
  if (cachedMembers.edges.length <= MEMBERS_REFRESH_LIMIT) return cachedMembers

  const edges = cachedMembers.edges.slice(0, MEMBERS_REFRESH_LIMIT)

  return { edges, pageInfo: { endCursor: edges.at(-1)?.cursor, hasNextPage: true } }
}

// Opening the same organization again while its refresh is on the way waits for that refresh,
//   asking a second time would only abort it.
let pendingRefresh: { key: string; members: ReturnType<typeof loadMembers> } | undefined

const refreshMembers = (organization: MemberOrganization, first: number) => {
  const key = `${organization.id}:${first}`

  if (pendingRefresh?.key === key) return pendingRefresh.members

  // Without a cursor the fresh members replace the cached ones, the members which joined
  //   or left in the meantime included.
  const members = loadMembers(organization, first).finally(() => {
    if (pendingRefresh?.members === members) pendingRefresh = undefined
  })

  pendingRefresh = { key, members }

  return members
}

const organizationMembersPage = useAutoCompleteChildPage(async (parentOption, cursor) => {
  const { object: organization } = parentOption as AutoCompleteCustomerGenericOption

  if (organization?.__typename !== 'Organization') return

  if (cursor) return loadMembers(organization, MEMBERS_PAGE_SIZE, cursor)

  const cachedMembers = readCachedMembers(organization)

  if (!cachedMembers?.edges.length) return loadMembers(organization, MEMBERS_PAGE_SIZE)

  const shownMembers = firstCachedMembers(cachedMembers)

  // The members known already are shown at once and refreshed in the background.
  return {
    ...buildMemberPage(shownMembers, organization),
    refresh: refreshMembers(organization, Math.max(shownMembers.edges.length, MEMBERS_PAGE_SIZE)),
  }
})

// eslint-disable-next-line vue/no-mutating-props
Object.assign(props.context, {
  optionIconComponent: markRaw(FieldCustomerOptionIcon),
  initialOptionBuilder: (
    initialEntityObject: ObjectLike,
    value: SelectValue,
    context: Props['context'],
  ) => {
    if (!context.belongsToObjectField || !initialEntityObject) return null

    const belongsToObject = initialEntityObject[context.belongsToObjectField]

    if (!belongsToObject) return null

    return buildEntityOption(belongsToObject)
  },
  gqlQuery: AutocompleteSearchGenericDocument,
  additionalQueryParams: {
    onlyIn: ['User', 'Organization'],
  },
  limit: props.context.limit ?? 25,
  autocompleteOptionsPreprocessor: (
    autocompleteOptions: (AutoCompleteCustomerGenericOption & AutoCompleteOption)[],
  ) =>
    autocompleteOptions.map((autocompleteOption) => {
      if (!autocompleteOption.object || autocompleteOption.object.__typename !== 'Organization')
        return autocompleteOption

      autocompleteOption.disabled = true

      // The heading of an organization counts its members ('%s people').
      autocompleteOption.hasChildren = Number(autocompleteOption.headingPlaceholder?.at(0)) > 0

      return autocompleteOption
    }),
  childPage: organizationMembersPage,
  actions,
  emptyInitialLabelText: emptyInitialLabelText(),
})
</script>

<template>
  <FieldAutoCompleteInput
    :context="context"
    v-bind="$attrs"
    @search-interaction-update="onSearchInteractionUpdate"
    @keydown-filter-input="onKeydownFilterInput"
  />
</template>
