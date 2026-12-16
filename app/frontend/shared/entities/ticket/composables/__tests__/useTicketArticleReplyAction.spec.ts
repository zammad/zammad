// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createNode, type FormKitNode } from '@formkit/core'
import { shallowRef } from 'vue'

import type { FormRef } from '#shared/components/Form/types.ts'
import type { TicketArticle } from '#shared/entities/ticket/types.ts'
import { createEligibleTicketArticleReplyData } from '#shared/entities/ticket-article/action/plugins/__tests__/utils.ts'
import { replyToEmail } from '#shared/entities/ticket-article/action/plugins/email/reply.ts'
import type { ConfigList } from '#shared/types/store.ts'

import { useTicketArticleReplyAction } from '../useTicketArticleReplyAction.ts'

const createForm = (formInitialSettled: boolean, formNode?: FormKitNode) => {
  const updateChangedFields = vi.fn()

  const form = shallowRef<FormRef | undefined>({
    formNode,
    formInitialSettled,
    updateChangedFields,
  } as unknown as FormRef)

  return { form, updateChangedFields }
}

describe('useTicketArticleReplyAction', () => {
  describe('openReplyForm', () => {
    it('opens the reply in a settled form', async () => {
      const formNode = createNode({ type: 'group', name: 'form' })
      const opened = vi.fn()
      formNode.on('article-reply-open', opened)

      const { form, updateChangedFields } = createForm(true, formNode)
      const showArticleReply = vi.fn()

      const { openReplyForm } = useTicketArticleReplyAction(form, showArticleReply)

      await openReplyForm({ articleType: 'email' })

      expect(showArticleReply).toHaveBeenCalled()
      expect(updateChangedFields).toHaveBeenCalledWith({ articleType: { value: 'email' } })
      expect(opened).toHaveBeenCalledWith(expect.objectContaining({ payload: 'email' }))
    })

    it.each([
      ['without its form node', undefined],
      ['with its form node', createNode({ type: 'group', name: 'form' })],
    ])('leaves a form alone before its first settlement (%s)', async (_, formNode) => {
      const { form, updateChangedFields } = createForm(false, formNode)
      const showArticleReply = vi.fn()

      const { openReplyForm } = useTicketArticleReplyAction(form, showArticleReply)

      await expect(openReplyForm({ articleType: 'email' })).resolves.toBeUndefined()

      expect(showArticleReply).not.toHaveBeenCalled()
      expect(updateChangedFields).not.toHaveBeenCalled()
    })
  })

  describe('getNewArticleBody', () => {
    const createFormWithBody = (
      context: Record<string, unknown>,
      value = '<p>my previous draft</p>',
    ) => {
      const bodyNode = {
        value,
        context,
      } as unknown as FormKitNode

      return shallowRef<FormRef | undefined>({
        getNodeByName: (name: string) => (name === 'body' ? bodyNode : undefined),
      } as unknown as FormRef)
    }

    it('reads the draft from the body field while its editor is still loading', () => {
      // Like the placeholder of the editor wrapper until the editor component has loaded.
      const form = createFormWithBody({ getEditorValue: () => '' })

      const { getNewArticleBody } = useTicketArticleReplyAction(form, vi.fn())

      expect(getNewArticleBody('text/html')).toBe('<p>my previous draft</p>')
    })

    describe('with a plain text draft while the editor is still loading', () => {
      const smsDraft = 'Copy <ID>\n\nNext\nline &amp;'

      const createFormWithSmsDraft = () =>
        createFormWithBody({ contentType: 'text/plain', getEditorValue: () => '' }, smsDraft)

      // Like the plain text editor, which keeps the blank line as two hard breaks.
      it('gives it as HTML', () => {
        const { getNewArticleBody } = useTicketArticleReplyAction(createFormWithSmsDraft(), vi.fn())

        expect(getNewArticleBody('text/html')).toBe(
          '<p>Copy &lt;ID&gt;<br><br>Next<br>line &amp;amp;</p>',
        )
        expect(getNewArticleBody('text/plain')).toBe(smsDraft)
      })

      it.each([
        ['without a quote', false],
        ['with a quote', true],
      ])('keeps it in an email reply (%s)', async (_, fullQuote) => {
        const { getNewArticleBody } = useTicketArticleReplyAction(createFormWithSmsDraft(), vi.fn())
        const { ticket, article } = createEligibleTicketArticleReplyData('email')
        const config = {
          ui_ticket_zoom_article_email_full_quote: fullQuote,
          ui_ticket_zoom_article_email_full_quote_header: false,
        } as unknown as ConfigList
        const openReplyForm = vi.fn()

        await replyToEmail(
          ticket,
          article as TicketArticle,
          { formId: 'form-ticket-edit', openReplyForm, getNewArticleBody },
          config,
        )

        const { body } = openReplyForm.mock.calls[0][0]

        expect(body).toContain('<p>Copy &lt;ID&gt;<br><br>Next<br>line &amp;amp;</p>')
        expect(body.includes('<blockquote')).toBe(fullQuote)
      })
    })

    it('gives no plain text of an HTML draft while the editor is still loading', () => {
      const form = createFormWithBody({ contentType: 'text/html', getEditorValue: () => '' })

      const { getNewArticleBody } = useTicketArticleReplyAction(form, vi.fn())

      expect(getNewArticleBody('text/plain')).toBe('')
    })

    it('reads the content of the loaded editor', () => {
      const getEditorValue = vi.fn(() => '<p>typed in the editor</p>')
      const form = createFormWithBody({ _loaded: true, getEditorValue })

      const { getNewArticleBody } = useTicketArticleReplyAction(form, vi.fn())

      expect(getNewArticleBody('text/html')).toBe('<p>typed in the editor</p>')
      expect(getEditorValue).toHaveBeenCalledWith('text/html')
    })
  })
})
