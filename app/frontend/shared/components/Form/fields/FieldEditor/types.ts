// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { EXTENSION_NAME as TEXT_TOOL_EXTENSION_NAME } from '#shared/components/Form/fields/FieldEditor/extensions/AiAssistantTextTools.ts'
import type { LinkFormVariant } from '#shared/components/Form/fields/FieldEditor/features/link/types.ts'
import type { KeyboardShortcutKey } from '#shared/composables/useKeyboardShortcut/types.ts'
import type {
  KnowledgeBaseAnswerSuggestionsQuery,
  MentionSuggestionsQuery,
  TextModuleSuggestionsQuery,
} from '#shared/graphql/types.ts'
import type { ConfigList } from '#shared/types/config.ts'
import type { ConfidentTake } from '#shared/types/utils.ts'
import type { ImageFileData } from '#shared/utils/files.ts'

import type { FormKitEvent } from '@formkit/core'
import type { Except } from 'type-fest'
import type { Component, Ref } from 'vue'

export interface PossibleSignature {
  position?: number
  renderedBody: string
  internalId: number
}

declare module '@tiptap/core' {
  interface Commands<ReturnType> {
    signature: {
      addSignature: (
        signature: Omit<PossibleSignature, 'position'> & {
          position: string
          from: number
        },
      ) => ReturnType
      removeSignature: () => ReturnType
    }
    mentions: {
      openUserMention: () => ReturnType
      openTextMention: () => ReturnType
      openKnowledgeBaseMention: () => ReturnType
      insertKnowledgeBaseAnswer: (translationId: ID) => ReturnType
    }
    images: {
      /** Inserts at `position` when given, e.g. where a file was dropped, else at the selection. */
      setImages(images: ImageFileData[], position?: number): ReturnType
    }
    aiAssistantTextTools: {
      modifyTextWithAi: (textToolId: ID) => ReturnType
    }
    link: {
      toggleLink: (args: { href: string }) => ReturnType // command is set in the library extension
      openLinkForm: (variant?: LinkFormVariant) => ReturnType
      closeLinkForm: () => ReturnType
    }
    videoEmbed: {
      openVideoEmbedForm: () => ReturnType
      closeVideoEmbedForm: () => ReturnType
    }
  }
}

export type MentionUserItem = ConfidentTake<MentionSuggestionsQuery, 'mentionSuggestions'>[number]

export type MentionKnowledgeBaseItem = ConfidentTake<
  KnowledgeBaseAnswerSuggestionsQuery,
  'knowledgeBaseAnswerSuggestions'
>[number]

export type MentionKnowledgeBaseRelatedAnswer = Omit<MentionKnowledgeBaseItem, '__typename'>

export type MentionKnowledgeBaseRelatedSection = 'linked' | 'suggested'

// An entry of the list offered before a search term is typed.
export interface MentionKnowledgeBaseRelatedItem extends MentionKnowledgeBaseRelatedAnswer {
  section: MentionKnowledgeBaseRelatedSection
}

export interface MentionKnowledgeBaseRelatedAnswers {
  linked: MentionKnowledgeBaseRelatedAnswer[]
  // Never contains a linked answer, and stays empty until the suggestions are ready.
  suggested: MentionKnowledgeBaseRelatedAnswer[]
}

export type MentionTextItem = ConfidentTake<
  TextModuleSuggestionsQuery,
  'textModuleSuggestions'
>[number]

export type MentionType = 'user' | 'knowledge-base' | 'text'
export type EditorContentType = 'text/html' | 'text/plain'

export interface FieldEditorContext {
  addSignature(signature: PossibleSignature): void
  removeSignature(): void
  focus(): void
  getEditorValue(type: EditorContentType): string
  // Hands over the images that were pasted or dropped but are still being read, in the content as it
  //   would have been with them, which they no longer reach. Nothing when none is on its way; not
  //   offered before the editor is loaded.
  takeContentWithImagesOnTheirWay?(): Promise<string> | undefined
  // Only offered by editors with the knowledge base mention (`??`).
  insertKnowledgeBaseAnswer?(translationId: ID): void
  signature?: Pick<PossibleSignature, 'internalId' | 'renderedBody'> | null
  signatureEnabled?: boolean
}

// `reduced`: paragraphs, line breaks, links and images that stay embedded in the HTML, with text
//   modules as the only suggestions.
export type EditorExtensionSet = 'basic' | 'reduced'

export interface FieldEditorNotice {
  // Tells one notice from the next: a notice the user dismissed is shown again under another key.
  key: string
  // A source string, translated where it is shown.
  text: string
  // Values for the `%s` placeholders of `text`, inserted as they are.
  textPlaceholder?: string[]
}

export interface FieldEditorProps {
  placeholder?: string
  groupId?: string
  ticketId?: string
  customerId?: string
  inline?: boolean
  alternativeBackground?: boolean
  extensionSet?: EditorExtensionSet
  signature?: Pick<PossibleSignature, 'internalId' | 'renderedBody'> | null
  /**
   * Whether the current article type carries a signature. The editor reconciles its
   * content against `signature` whenever this or `signature` changes.
   *
   * Must be statically declared in the field schema: engagement is decided once at
   * editor creation. When absent, no signature handling is wired up at all and the
   * editor never touches signature nodes (e.g. article edit forms, notes, KB).
   */
  signatureEnabled?: boolean
  reset?: () => void
  organizationId?: string
  /**
   * @default 'text/html'
   */
  contentType?: EditorContentType
  /**
   * Shown below the toolbar for as long as it is set, unless the user dismisses it. Only the
   * desktop editor renders it.
   */
  notice?: FieldEditorNotice
  /**
   * "meta" represents an object, where the key is a plugin, and the value is an object with plugin-specific options
   */
  meta?: {
    footer?: {
      disabled?: boolean
      text?: string
      maxlength?: number
      warningLength?: number
      allowExceedMaxLength?: boolean
    }
    image?: {
      disabled?: boolean
    }
    mentionText?: {
      disabled?: boolean
      // where to get id for the current customer
      customerNodeName?: string
      // where to get id for the current group
      groupNodeName?: string
    }
    mentionKnowledgeBase?: {
      disabled?: boolean
      // who gets the list in this editor, instead of agents with ticket access
      permission?: string[]
      // where to put attachments from knowledge base, if any are available
      attachmentsNodeName?: string
      // answers related to the record being edited, offered before a search term is typed;
      //   a getter, because the reactive field context would unwrap a ref
      relatedAnswers?: () => MentionKnowledgeBaseRelatedAnswers
    }
    mentionUser?: {
      disabled?: boolean
      // where to get groupId for user mention query
      groupNodeName?: string
    }
    [TEXT_TOOL_EXTENSION_NAME]?: {
      disabled?: boolean
      // where to get id for the current customer
      customerNodeName?: string
      // where to get id for the current organization
      organizationNodeName?: string
      // where to get id for the current group
      groupNodeName?: string
    }
    // Opt-in tools, off unless the field declares the key. See `optInExtensionNames`.
    knowledgeBaseAnswerLink?: {
      disabled?: boolean
    }
    videoEmbed?: {
      disabled?: boolean
    }
  }
}

export type EditorCustomExtensions = keyof ConfidentTake<FieldEditorProps, 'meta'>

declare module '@tiptap/vue-3' {
  interface EditorEvents {
    'cancel-ai-assistant-text-tools-updates': void
    'inline-images-replaced': void
    'resize-image': {
      position: number
    }
    'toggle-visibility': {
      name: string
      active: boolean
    }
  }
}

declare module '@tiptap/core' {
  interface Storage {
    [TEXT_TOOL_EXTENSION_NAME]: {
      showAiTextLoader: Ref<boolean>
    }
  }
}

export interface EditorButton {
  id: string
  name: string
  /**
   * @type FieldEditorClass['actionBar']['button']['action']
   *
   * @info
   * use `getFieldEditorClasses()` to get the class for the action.
   * Define it in `initializeFieldEditorClasses()` invocation for the mobile/desktop field
   * */
  class?: string
  icon: string
  label?: string
  labelClass?: string
  contentType: EditorContentType[]
  /**
   * Node or mark name the highlight is decided by, when the tool is not named after one itself:
   * `knowledgeBaseAnswerLink` writes the `link` mark rather than a mark of its own.
   */
  activeName?: string
  /**
   * Attributes the highlighted node or mark must carry, so that tools sharing one can tell their
   * own writing apart — a heading by its level, a link by whether it points at an answer.
   */
  attributes?: Record<string, unknown>
  command?: (e: MouseEvent) => void
  disabled?: boolean
  /** The catalogue row of the key that runs the same command, named on the button and menu entry. */
  keyboardShortcut?: KeyboardShortcutKey
  showDivider?: boolean
  dividerClass?: string
  permission?: string
  show?: (config?: ConfigList) => boolean
  subMenu?: Component | Except<EditorButton, 'subMenu'>[]
}

export interface SetFloatingPopoverOptions {
  onClose?: () => void
  /** Element to place the popover against, instead of the text under the caret. */
  anchor?: HTMLElement
}

export interface EditChangePayload {
  submitToStopEditing: (waitForCallback: () => Promise<boolean>) => void
}
export type EditorChangeCallback = (event: FormKitEvent) => void

export interface EditorChangeEvent extends FormKitEvent {
  payload: EditChangePayload
}

export interface LoadImagesOptions {
  attachNonInlineFiles: boolean
  /** Where the images go, e.g. where the files were dropped. Without it, they go to the selection. */
  position?: number
}

export interface FileDragOverElementOptions {
  /** Whether the element takes the dragged files. Without it, it takes any. */
  accepts?: (event: DragEvent) => boolean
}
