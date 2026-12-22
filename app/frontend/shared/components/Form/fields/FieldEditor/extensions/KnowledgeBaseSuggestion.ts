// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import Mention, { type MentionOptions } from '@tiptap/extension-mention'
import { cloneDeep } from 'lodash-es'

import {
  claimInlineImages,
  getEditorFormId,
} from '#shared/components/Form/fields/FieldEditor/features/image-handler/inlineImageUploads.ts'
import buildMentionSuggestion, {
  openSuggestion,
} from '#shared/components/Form/fields/FieldEditor/features/suggestions/suggestions.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { getNodeByName } from '#shared/components/Form/utils.ts'
import type { StoredFile } from '#shared/graphql/types.ts'
import { MutationHandler, QueryHandler } from '#shared/server/apollo/handler/index.ts'
import { debouncedQuery, htmlCleanup } from '#shared/utils/helpers.ts'

import { useKnowledgeBaseAnswerSuggestionContentTransformMutation } from '../graphql/mutations/knowledgeBase/suggestion/content/transform.api.ts'
import { useKnowledgeBaseAnswerSuggestionsLazyQuery } from '../graphql/queries/knowledgeBase/answerSuggestions.api.ts'

import type {
  FieldEditorProps,
  MentionKnowledgeBaseItem,
  MentionKnowledgeBaseRelatedAnswer,
  MentionKnowledgeBaseRelatedItem,
  MentionKnowledgeBaseRelatedSection,
} from '../types.ts'
import type { CommandProps, EditorEvents } from '@tiptap/core'
import type { Ref } from 'vue'

export const EXTENSION_NAME = 'mentionKnowledgeBase'

export const KNOWLEDGE_BASE_ACTIVATOR = '??'

const toRelatedMention = (
  answer: MentionKnowledgeBaseRelatedAnswer,
  section: MentionKnowledgeBaseRelatedSection,
): MentionKnowledgeBaseRelatedItem => ({ ...answer, section })

interface KnowledgeBaseMentionOptions extends MentionOptions {
  permission: string | string[]
  loadAnswerContent: (translationId: ID, isStillWanted: () => boolean) => Promise<string | Element>
}

// Built once, the editor's own functions come in through `configure()`: TipTap's `extend()` keeps
//   the new extension as `child` of the shared `Mention`, and nothing clears it again, so one built
//   per editor would keep the last editor's form alive.
const KnowledgeBaseMention = Mention.extend<KnowledgeBaseMentionOptions>({
  name: EXTENSION_NAME,
  addCommands() {
    const { loadAnswerContent } = this.options

    return {
      openKnowledgeBaseMention: () => openSuggestion(KNOWLEDGE_BASE_ACTIVATOR),
      insertKnowledgeBaseAnswer:
        (translationId: ID) =>
        ({ editor, dispatch }: CommandProps) => {
          if (!dispatch) return true

          // Taken now, so the answer replaces the current selection. Text typed at either edge while the
          //   content loads stays outside the replaced range.
          let { from, to } = editor.state.selection

          const trackPosition = ({
            transaction,
            appendedTransactions,
          }: EditorEvents['transaction']) => {
            ;[transaction, ...appendedTransactions].forEach((tr) => {
              from = tr.mapping.map(from)
              to = Math.max(from, tr.mapping.map(to, -1))
            })
          }

          editor.on('transaction', trackPosition)

          loadAnswerContent(translationId, () => !editor.isDestroyed)
            .then((content) => {
              if (!content || editor.isDestroyed) return

              claimInlineImages(getEditorFormId(editor), content)
              editor.chain().focus().insertContentAt({ from, to }, content).run()
            })
            // A failed request is already notified by the handler, and inserts nothing.
            .catch(() => {})
            .finally(() => editor.off('transaction', trackPosition))

          return true
        },
    }
  },
})

export default (context: Ref<FormFieldContext<FieldEditorProps>>) => {
  const queryHandler = new QueryHandler(useKnowledgeBaseAnswerSuggestionsLazyQuery())

  const getKnowledgeBaseMentions = async (query: string) => {
    const { data } = await queryHandler.query({ variables: { query } })
    return data?.knowledgeBaseAnswerSuggestions || []
  }

  const searchKnowledgeBaseMentions = debouncedQuery(
    async ({ query }: { query: string }) => getKnowledgeBaseMentions(query),
    [],
    200,
  )

  // Offered before a search term is typed: the answers linked to the edited record first, then the
  //   suggested ones.
  const getRelatedMentions = (): MentionKnowledgeBaseRelatedItem[] => {
    const relatedAnswers = context.value.meta?.[EXTENSION_NAME]?.relatedAnswers?.()
    if (!relatedAnswers) return []

    return [
      ...relatedAnswers.linked.map((answer) => toRelatedMention(answer, 'linked')),
      ...relatedAnswers.suggested.map((answer) => toRelatedMention(answer, 'suggested')),
    ]
  }

  const translateHandler = new MutationHandler(
    useKnowledgeBaseAnswerSuggestionContentTransformMutation(),
  )

  // Shared by `??` and the insert from outside the editor, so both bring the same content.
  //   Attachments are only added while the answer is still wanted: the editor that asked for it is
  //   there, and so is the search it replaces. Without a form, like in a chat message, the images
  //   come embedded and there are no attachments.
  const loadAnswerContent = async (translationId: ID, isStillWanted: () => boolean) => {
    const { meta: editorMeta = {}, formId } = context.value
    const meta = editorMeta[EXTENSION_NAME] || {}

    const result = await translateHandler.send({
      translationId,
      formId: formId || null,
    })

    if (!isStillWanted()) return ''

    const attachmentsNodeName = meta?.attachmentsNodeName

    if (attachmentsNodeName) {
      const attachmentField = getNodeByName(context.value.formId, attachmentsNodeName)

      const existingAttachments = (cloneDeep(attachmentField?.value) || []) as StoredFile[]
      const newAttachments =
        result?.knowledgeBaseAnswerSuggestionContentTransform?.attachments || []

      attachmentField?.input?.([...existingAttachments, ...newAttachments])
    }

    return htmlCleanup(result?.knowledgeBaseAnswerSuggestionContentTransform?.body || '')
  }

  return KnowledgeBaseMention.configure({
    // An editor outside of a ticket names who gets the list in it, like the chat composer.
    permission: context.value.meta?.[EXTENSION_NAME]?.permission ?? ['ticket.agent'],
    loadAnswerContent,
    suggestion: buildMentionSuggestion<MentionKnowledgeBaseItem | MentionKnowledgeBaseRelatedItem>({
      activator: KNOWLEDGE_BASE_ACTIVATOR,
      type: 'knowledge-base',
      label: __('Knowledge base articles'),
      placeholder: __('Start typing to search in knowledge base…'),
      insert: (props: MentionKnowledgeBaseItem | MentionKnowledgeBaseRelatedItem, isStillWanted) =>
        loadAnswerContent(props.id, isStillWanted),
      // The related answers are at hand, so they skip the debounce. A search still on its way when the
      //   term is cleared is discarded by the suggestion plugin.
      items: ({ query }) => (query ? searchKnowledgeBaseMentions({ query }) : getRelatedMentions()),
      // The related answers may still be loading when `??` opens.
      defaultListSource: getRelatedMentions,
    }),
  })
}
