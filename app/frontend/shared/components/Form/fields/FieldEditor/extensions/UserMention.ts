// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/
import Link from '@tiptap/extension-link'
import Mention, { type MentionOptions } from '@tiptap/extension-mention'

import {
  NotificationTypes,
  useNotifications,
} from '#shared/components/CommonNotifications/index.ts'
import buildMentionSuggestion, {
  openSuggestion,
} from '#shared/components/Form/fields/FieldEditor/features/suggestions/suggestions.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { getNodeByName } from '#shared/components/Form/utils.ts'
import { ensureGraphqlId } from '#shared/graphql/utils.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import { useApplicationStore } from '#shared/stores/application.ts'
import { debouncedQuery } from '#shared/utils/helpers.ts'

import { useMentionSuggestionsLazyQuery } from '../graphql/queries/mention/mentionSuggestions.api.ts'

import type { FieldEditorProps, MentionUserItem } from '../types.ts'
import type { MarkConfig, ParentConfig } from '@tiptap/core'
import type { Ref } from 'vue'

export const EXTENSION_NAME = 'mentionUser'
const EXTENSION_LINK_NAME = 'mentionUserLink'

export const USER_MENTION_ACTIVATOR = '@@'

// Built once: TipTap's `extend()` keeps the new extension as `child` of the shared `Mention`, and
//   nothing clears it again, so one built per editor would keep the last editor's form alive.
const MentionExtension = Mention.extend({
  name: EXTENSION_NAME,
  addCommands: () => ({
    openUserMention: () => openSuggestion(USER_MENTION_ACTIVATOR),
  }),
  addOptions() {
    return {
      ...(this as unknown as { parent: () => MentionOptions }).parent?.(),
      permission: 'ticket.agent',
    }
  },
})

export default (context: Ref<FormFieldContext<FieldEditorProps>>) => {
  const app = useApplicationStore()
  const queryMentionsHandler = new QueryHandler(useMentionSuggestionsLazyQuery())

  const getUserMentions = async (query: string, group: string) => {
    const { data } = await queryMentionsHandler.query({
      variables: {
        query,
        groupId: ensureGraphqlId('Group', group),
      },
    })
    return data?.mentionSuggestions || []
  }

  return MentionExtension.configure({
    suggestion: buildMentionSuggestion({
      activator: USER_MENTION_ACTIVATOR,
      type: 'user',
      label: __('Users'),
      placeholder: __('Start typing to search for users…'),
      insert(props: MentionUserItem) {
        const { fqdn, http_type: httpType } = app.config
        // app/assets/javascripts/app/lib/base/jquery.textmodule.js:705
        const origin = `${httpType}://${fqdn}`
        const href = `${origin}/#user/profile/${props.internalId}`
        const text = props.fullname || props.email || ''
        return [
          {
            type: 'text',
            text,
            marks: [
              {
                type: EXTENSION_LINK_NAME,
                attrs: {
                  href,
                  target: null,
                  'data-mention-user-id': props.internalId,
                },
              },
            ],
          },
        ]
      },
      items: debouncedQuery(
        async ({ query }) => {
          if (!query) return []
          let { groupId: group } = context.value
          if (!group) {
            const { meta, formId } = context.value
            const groupNodeName = meta?.[EXTENSION_NAME]?.groupNodeName
            if (groupNodeName) {
              const groupNode = getNodeByName(formId, groupNodeName)
              group = groupNode?.value as string
            }
          }
          if (!group) {
            const notifications = useNotifications()
            notifications.notify({
              id: 'mention-user-required-group',
              message: __('Before you mention a user, please select a group.'),
              type: NotificationTypes.Warn,
            })
            return []
          }
          return getUserMentions(query, group)
        },
        [],
        200,
      ),
    }),
  })
}

export const UserLink = Link.extend({
  name: EXTENSION_LINK_NAME,
  addAttributes() {
    return {
      // TODO: Check if this explicit typing is still needed after the release of TipTap version. > ^3.3
      ...(
        this as unknown as {
          parent: ParentConfig<MarkConfig<unknown, Storage>>['addAttributes']
        }
      ).parent?.(),
      href: {
        default: null,
      },
      'data-mention-user-id': {
        default: null,
        // TODO: Check if this explicit typing is still needed after the release of TipTap version.  > ^3.3
        parseHTML: (element: HTMLElement) => element.dataset.mentionUserId,
        // TODO: Check if this explicit typing is still needed after the release of TipTap version.  > ^3.3
        renderHTML: (attributes: Record<string, unknown>) => ({
          'data-mention-user-id': attributes['data-mention-user-id'],
        }),
      },
    }
  },
}).configure({
  openOnClick: false,
  autolink: false,
})
