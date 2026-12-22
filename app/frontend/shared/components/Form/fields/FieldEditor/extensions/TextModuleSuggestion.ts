// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import Mention, { type MentionOptions } from '@tiptap/extension-mention'
import { type Ref } from 'vue'

import buildMentionSuggestion, {
  openSuggestion,
} from '#shared/components/Form/fields/FieldEditor/features/suggestions/suggestions.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { getNodeByName } from '#shared/components/Form/utils.ts'
import { ensureGraphqlId } from '#shared/graphql/utils.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import { debouncedQuery, htmlCleanup } from '#shared/utils/helpers.ts'

import { useTextModuleSuggestionsLazyQuery } from '../graphql/queries/textModule/textModuleSuggestions.api.ts'

import type { FieldEditorProps, MentionTextItem } from '../types.ts'

export const EXTENSION_NAME = 'mentionText'

export const TEXT_MODULE_ACTIVATOR = '::'

const LIMIT_QUERY_MODULES = 10

// Built once: TipTap's `extend()` keeps the new extension as `child` of the shared `Mention`, and
//   nothing clears it again, so one built per editor would keep the last editor's form alive.
const MentionExtension = Mention.extend({
  name: EXTENSION_NAME,
  addCommands: () => ({
    openTextMention: () => openSuggestion(TEXT_MODULE_ACTIVATOR),
  }),
  addOptions() {
    return {
      ...(this as unknown as { parent: () => MentionOptions }).parent?.(),
      permission: 'ticket.agent',
    }
  },
})

export default (context: Ref<FormFieldContext<FieldEditorProps>>) => {
  const queryHandler = new QueryHandler(useTextModuleSuggestionsLazyQuery())

  const getTextModules = async (query: string) => {
    const { meta: editorMeta = {}, formId } = context.value

    const meta = editorMeta[EXTENSION_NAME] || {}
    const { ticketId } = context.value
    let { customerId, groupId } = context.value

    if (!customerId && meta.customerNodeName) {
      const node = getNodeByName(formId, meta.customerNodeName)
      customerId = node?.value as string
    }

    if (!groupId && meta.groupNodeName) {
      const node = getNodeByName(formId, meta.groupNodeName)
      groupId = node?.value as string
    }

    const { data } = await queryHandler.query({
      variables: {
        query,
        customerId: customerId ? ensureGraphqlId('User', customerId) : undefined,
        groupId: groupId ? ensureGraphqlId('Group', groupId) : undefined,
        ticketId: ticketId ? ensureGraphqlId('Ticket', ticketId) : undefined,
        limit: LIMIT_QUERY_MODULES,
      },
    })
    return data?.textModuleSuggestions || []
  }

  return MentionExtension.configure({
    suggestion: buildMentionSuggestion({
      activator: TEXT_MODULE_ACTIVATOR,
      type: 'text',
      label: __('Text modules'),
      placeholder: __('Start typing to search for text modules…'),
      showsDefaultList: true,
      insert(item: MentionTextItem) {
        return htmlCleanup(item.renderedContent || '')
      },
      items: debouncedQuery(async ({ query }) => getTextModules(query), [], 200),
    }),
  })
}
