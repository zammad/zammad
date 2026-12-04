// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { nextTick } from 'vue'

import type {
  EditorContentType,
  FieldEditorContext,
} from '#shared/components/Form/fields/FieldEditor/types.ts'
import type { FormRefParameter, FormSchemaField } from '#shared/components/Form/types.ts'
import type { TicketArticlePerformOptions } from '#shared/entities/ticket-article/action/plugins/types.ts'
import testFlags from '#shared/utils/testFlags.ts'

import type { FormKitNode } from '@formkit/core'

// A settlement can start again while waiting for the previous one, e.g. by the body input below.
const waitUntilSettled = async (node: FormKitNode): Promise<void> => {
  await node.settled
  if (!node.isSettled) return waitUntilSettled(node)
}

export const useTicketArticleReplyAction = (
  form: FormRefParameter,
  showArticleReply: () => void | Promise<void>,
) => {
  const openReplyForm: TicketArticlePerformOptions['openReplyForm'] = async (values = {}) => {
    const formNode = form.value?.formNode as FormKitNode

    await showArticleReply()

    const { articleType, ...otherOptions } = values

    if (formNode.context) {
      Object.assign(formNode.context, { _open: true })
    }

    const changedArticleFields: Record<string, Partial<FormSchemaField>> = {
      articleType: {
        value: articleType,
      },
    }

    for (const [key, value] of Object.entries(otherOptions)) {
      changedArticleFields[key] = {
        value,
      }
      // TODO: make handling more generic(?)
      if (key === 'to' || key === 'cc') {
        const options = Array.isArray(value)
          ? value.map((v) => ({ value: v, label: v }))
          : [{ value, label: value }]

        changedArticleFields[key].props ||= {}
        changedArticleFields[key].props.options = options
      }
    }

    form.value?.updateChangedFields(changedArticleFields)

    formNode.emit('article-reply-open', articleType)

    //.Required for firefox to stabilize the quoted text
    if (changedArticleFields.body?.value !== undefined) {
      const bodyValue = changedArticleFields.body.value

      formNode?.settled?.then(() => {
        const bodyNode = form.value?.getNodeByName('body')
        if (!bodyNode || bodyNode.value === bodyValue) return
        bodyNode.input(bodyValue, false)
      })
    }

    const context = formNode.find('body', 'name')?.context as FieldEditorContext | undefined

    context?.focus()

    // Keep _open set until the opening has fully settled (the article defaults and their cascades,
    // e.g. article type -> internal, are applied over several ticks). Clearing it too early would
    // let those programmatic commits look like user edits.
    nextTick(async () => {
      await waitUntilSettled(formNode)
      if (formNode.context) {
        Object.assign(formNode.context, { _open: false })
      }
      testFlags.set('ticket-article-reply.settled')
    })
  }

  const getNewArticleBody = (type: EditorContentType): string => {
    const bodyElement = form.value?.getNodeByName('body')
    if (!bodyElement) return ''
    const getEditorValue = bodyElement.context?.getEditorValue
    return typeof getEditorValue === 'function' ? getEditorValue(type) : ''
  }

  return {
    openReplyForm,
    getNewArticleBody,
  }
}
