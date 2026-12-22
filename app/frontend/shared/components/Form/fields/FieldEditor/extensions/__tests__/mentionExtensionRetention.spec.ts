// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import Document from '@tiptap/extension-document'
import Mention from '@tiptap/extension-mention'
import Paragraph from '@tiptap/extension-paragraph'
import Text from '@tiptap/extension-text'
import { Editor } from '@tiptap/vue-3'
import { createPinia, setActivePinia } from 'pinia'
import { effectScope, ref } from 'vue'

import '#tests/graphql/builders/mocks.ts'

import type { FieldEditorProps } from '#shared/components/Form/fields/FieldEditor/types.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'

import createKnowledgeBaseSuggestion from '../KnowledgeBaseSuggestion.ts'
import createTextModuleSuggestion from '../TextModuleSuggestion.ts'
import createUserMention from '../UserMention.ts'

import type { AnyExtension } from '@tiptap/core'

type ExtensionWithChild = AnyExtension & { child: ExtensionWithChild | null }

// Every extension TipTap still links to the module-level `Mention`.
const linkedFromMention = () => {
  const linked: ExtensionWithChild[] = []
  let current = (Mention as unknown as ExtensionWithChild).child

  while (current) {
    linked.push(current)
    current = current.child
  }

  return linked
}

const buildEditor = (createExtension: (context: never) => AnyExtension) => {
  const context = ref({ formId: 'form', meta: {} } as unknown as FormFieldContext<FieldEditorProps>)

  const scope = effectScope()
  const extension = scope.run(() => createExtension(context as never))!

  const editor = new Editor({ extensions: [Document, Paragraph, Text, extension] })

  return {
    extension,
    destroy: () => {
      editor.destroy()
      scope.stop()
    },
  }
}

describe.each([
  ['user mention', createUserMention, 'openUserMention'],
  ['text module suggestion', createTextModuleSuggestion, 'openTextMention'],
  ['knowledge base suggestion', createKnowledgeBaseSuggestion, 'openKnowledgeBaseMention'],
])('%s', (_name, createExtension, command) => {
  beforeEach(() => {
    setActivePinia(createPinia())
  })

  it('leaves no extension of a destroyed editor linked to the shared Mention', () => {
    // Loading the module builds its extension once, which may stay linked.
    const linkedBefore = linkedFromMention()

    const first = buildEditor(createExtension)
    first.destroy()

    const second = buildEditor(createExtension)
    second.destroy()

    expect(linkedFromMention()).toEqual(linkedBefore)
    expect(linkedFromMention()).not.toContain(first.extension)
    expect(linkedFromMention()).not.toContain(second.extension)
  })

  it('still gives every editor its own configured extension and command', () => {
    const first = buildEditor(createExtension)
    const second = buildEditor(createExtension)

    expect(first.extension).not.toBe(second.extension)
    expect(first.extension.options.suggestion).not.toBe(second.extension.options.suggestion)

    const editor = new Editor({
      extensions: [Document, Paragraph, Text, first.extension],
    })

    expect(editor.commands).toHaveProperty(command)

    editor.destroy()
    first.destroy()
    second.destroy()
  })
})
