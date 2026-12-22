// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { FormKit } from '@formkit/vue'
import { describe, expect, it, vi } from 'vitest'
import { page, userEvent } from 'vitest/browser'
import { h, type Component } from 'vue'

import { mountComponent } from '#tests/browser/utils.ts'

import { mockTextModuleSuggestionsQuery } from '#shared/components/Form/fields/FieldEditor/graphql/queries/textModule/textModuleSuggestions.mocks.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import CommonDialog from '#mobile/components/CommonDialog/CommonDialog.vue'

const mountDialogWithEditor = () => {
  const onClose = vi.fn()

  mountComponent(
    {
      render: () =>
        h(CommonDialog, { name: 'reply', label: 'Add reply', noAutofocus: true, onClose }, () =>
          h(FormKit as Component, { id: 'body', name: 'body', type: 'editor' }),
        ),
    },
    {},
    { permissions: ['ticket.agent'] },
  )

  return { editor: page.getByRole('textbox'), onClose }
}

describe('dialog with an editor', () => {
  it('stays open and keeps the text while Escape closes the list of suggestions', async () => {
    mockTextModuleSuggestionsQuery({
      textModuleSuggestions: [
        {
          id: convertToGraphQLId('TextModule', '2'),
          name: 'fwf - Für weitere Fragen stehe ich...',
          keywords: null,
          renderedContent: 'Für weitere Fragen stehe ich gerne zur Verfügung!',
        },
      ],
    })

    const { editor, onClose } = mountDialogWithEditor()

    await userEvent.type(editor, '::weitere')

    const popup = page.getByTestId('mention-text')

    await expect.element(popup).toBeInTheDocument()
    await userEvent.keyboard('{Escape}')
    await expect.element(popup).not.toBeInTheDocument()

    await expect.element(editor).toHaveFocus()

    await userEvent.keyboard(' Fragen')

    await expect.element(editor).toHaveTextContent('::weitere Fragen')
    expect(onClose).not.toHaveBeenCalled()
  })

  it('stays open and keeps the text on Escape without a list of suggestions', async () => {
    const { editor, onClose } = mountDialogWithEditor()

    await userEvent.type(editor, 'Hello')
    await userEvent.keyboard('{Escape}')

    await expect.element(editor).toHaveFocus()

    await userEvent.keyboard(' world')

    await expect.element(editor).toHaveTextContent('Hello world')
    expect(onClose).not.toHaveBeenCalled()
  })

  it('closes on Escape outside the editor', async () => {
    const { editor, onClose } = mountDialogWithEditor()

    await userEvent.type(editor, 'Hello')
    await userEvent.click(page.getByRole('dialog', { name: 'Add reply' }), {
      position: { x: 1, y: 1 },
    })
    await expect.element(editor).not.toHaveFocus()

    await userEvent.keyboard('{Escape}')

    await expect.poll(() => onClose).toHaveBeenCalledOnce()
  })
})
