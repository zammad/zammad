// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { TicketArticle } from '#shared/entities/ticket/types.ts'
import { EnumTicketArticleSenderName } from '#shared/graphql/types.ts'
import type { ConfigList } from '#shared/types/store.ts'

import { replyToEmail } from '../email/reply.ts'

import { createTicket, createTicketArticle } from './utils.ts'

import type { TicketArticlePerformOptions } from '../types.ts'

const addresses = (...list: { emailAddress: string; isSystemAddress?: boolean }[]) => ({
  raw: list.map((address) => address.emailAddress).join(', '),
  parsed: list.map(({ emailAddress, isSystemAddress = false }) => ({
    name: null,
    emailAddress,
    isSystemAddress,
  })),
})

const reply = async (article: ReturnType<typeof createTicketArticle>, all = false) => {
  const openReplyForm = vi.fn().mockResolvedValue(undefined)
  const options: TicketArticlePerformOptions = {
    formId: 'ticket-article-reply-form',
    openReplyForm,
    getNewArticleBody: () => '',
  }

  await replyToEmail(
    createTicket({ policy: { update: true } }),
    article as TicketArticle,
    options,
    {} as ConfigList,
    all,
  )

  return openReplyForm.mock.calls[0][0]
}

describe('replyToEmail recipients', () => {
  const article = createTicketArticle({
    sender: { name: EnumTicketArticleSenderName.Customer },
    type: { name: 'email', communication: true },
    author: { email: 'notify+abcdef@example.com' },
    replyTo: null,
    from: addresses({ emailAddress: 'Notify+AbCdEf@Example.com' }),
    to: addresses(
      { emailAddress: 'Zammad@example.com', isSystemAddress: true },
      { emailAddress: 'Other+XyZ@example.com' },
    ),
    cc: addresses(
      { emailAddress: 'notify+abcdef@example.com' },
      { emailAddress: 'Third+QrS@example.com' },
    ),
  })

  it('keeps the case of the sender address', async () => {
    expect(await reply(article)).toMatchObject({
      to: ['Notify+AbCdEf@Example.com'],
      cc: [],
    })
  })

  it('prefers the reply-to address and keeps its case', async () => {
    const articleWithReplyTo = {
      ...article,
      replyTo: addresses({ emailAddress: 'Reply+TokEn@Example.com' }),
    }

    expect(await reply(articleWithReplyTo)).toMatchObject({
      to: ['Reply+TokEn@Example.com'],
    })
  })

  it('finds an address in another case as a duplicate when replying to all', async () => {
    expect(await reply(article, true)).toMatchObject({
      to: ['Other+XyZ@example.com', 'Notify+AbCdEf@Example.com'],
      cc: ['Third+QrS@example.com'],
    })
  })

  it('finds an address in single quotes as a duplicate when replying to all', async () => {
    const articleWithQuotedSender = {
      ...article,
      from: addresses({ emailAddress: "'Notify+AbCdEf@Example.com'" }),
      to: addresses(
        { emailAddress: 'Zammad@example.com', isSystemAddress: true },
        { emailAddress: 'Notify+AbCdEf@Example.com' },
        { emailAddress: 'Other+XyZ@example.com' },
      ),
    }

    expect(await reply(articleWithQuotedSender, true)).toMatchObject({
      to: ['Other+XyZ@example.com', 'Notify+AbCdEf@Example.com'],
      cc: ['Third+QrS@example.com'],
    })
  })

  describe('when an agent sent the article', () => {
    const agentArticle = createTicketArticle({
      sender: { name: EnumTicketArticleSenderName.Agent },
      type: { name: 'email', communication: true },
      author: { email: 'jane+support@example.com' },
      replyTo: null,
      from: addresses({ emailAddress: 'Jane+Support@Example.com' }),
      to: addresses({ emailAddress: 'Customer@example.com' }),
      cc: null,
    })

    it('replies to the recipient of an article from the address of the agent', async () => {
      expect(await reply(agentArticle)).toMatchObject({
        to: ['Customer@example.com'],
      })
    })

    it('replies to the sender when the address of the agent is only a part of it', async () => {
      const articleFromLongerAddress = {
        ...agentArticle,
        from: addresses({ emailAddress: 'otherjane+support@example.com' }),
      }

      expect(await reply(articleFromLongerAddress)).toMatchObject({
        to: ['otherjane+support@example.com'],
      })
    })

    it('replies to the recipient when the address of the agent is in single quotes', async () => {
      const articleFromQuotedAddress = {
        ...agentArticle,
        from: addresses({ emailAddress: "'Jane+Support@Example.com'" }),
      }

      expect(await reply(articleFromQuotedAddress)).toMatchObject({
        to: ['Customer@example.com'],
      })
    })
  })
})
