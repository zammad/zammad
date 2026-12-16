// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type {
  EditorContentType,
  FieldEditorProps,
} from '#shared/components/Form/fields/FieldEditor/types.ts'
import type { FileUploaded } from '#shared/components/Form/fields/FieldFile/types.ts'
import type { SecurityValue } from '#shared/components/Form/fields/FieldSecurity/types.ts'
import type { FormRef, FormSubmitData } from '#shared/components/Form/types.ts'
import type {
  TicketArticle,
  TicketById,
  TicketFormData,
  TicketUpdateFormData,
} from '#shared/entities/ticket/types.ts'
import type { getTicketView } from '#shared/entities/ticket/utils/getTicketView.ts'
import type { AppName } from '#shared/types/app.ts'
import type { ConfigList } from '#shared/types/store.ts'
import type { MaybeRecord } from '#shared/types/utils.ts'
import type { AllowedFile } from '#shared/utils/files.ts'
import type { SelectionData } from '#shared/utils/selection.ts'

import type { ComputedRef } from 'vue'

export interface TicketArticleFormValues {
  articleType?: string
  body?: string
  internal?: boolean
  cc?: string[]
  subtype?: string
  inReplyTo?: string
  // Kept by the form for its own display only, never submitted.
  answeredArticleId?: ID
  to?: string[]
  subject?: string
  attachments?: FileUploaded[]
  contentType?: string
  security?: SecurityValue
  timeUnit?: number
  accountedTimeTypeId?: ID
}

export interface TicketArticlePerformOptions {
  selection?: SelectionData
  formId: string

  openReplyForm(values?: MaybeRecord<TicketArticleFormValues>): Promise<void>

  getNewArticleBody(type: EditorContentType): string
}

export interface CommonTicketAddOptions {
  view: ReturnType<typeof getTicketView>
  config: ConfigList
}

export interface TicketActionAddOptions extends CommonTicketAddOptions {
  recalculate(): void

  onDispose(callback: () => unknown): void
}

export type TicketTypeAddOptions = CommonTicketAddOptions

export type TicketViewPolicy = 'change' | 'read'
export type TicketViewPolicyMap = {
  agent?: TicketViewPolicy[]
  customer?: TicketViewPolicy[]
}

export interface TicketArticleAction {
  apps: AppName[]
  label: string // "name" in desktop view
  name: string // "type" in desktop view, but clashes with ArticleType
  icon: string
  view: TicketViewPolicyMap
  link?: string
  alwaysVisible?: boolean
  separatorTop?: boolean // desktop popover menu only
  // Puts the text selected in the article into the reply as a quote.
  quotesSelection?: boolean
  // Works in the ticket form, through `openReplyForm` or `getNewArticleBody`: usable only once the
  //   form has been set up (desktop only).
  requiresForm?: boolean

  // A returned promise keeps the triggering control in a pending state until it settles.
  perform?(
    ticket: TicketById,
    article: TicketArticle,
    options: TicketArticlePerformOptions,
  ): void | Promise<unknown>
}

export interface TicketArticleTypeReactiveFieldProps {
  validation: ComputedRef<null | string | Array<[rule: string, ...args: unknown[]]>>
  required: ComputedRef<boolean>
}

export interface TicketArticleTypeProps {
  validation?: string | Array<[rule: string, ...args: unknown[]]>
  required?: boolean
  accept?: string
  multiple?: boolean
  allowedFiles?: AllowedFile[]
  [index: string]: unknown
}

export interface TicketFieldsType {
  to: TicketArticleTypeProps
  cc: TicketArticleTypeProps
  subject: TicketArticleTypeProps
  body: TicketArticleTypeProps
  attachments: TicketArticleTypeProps
  security: TicketArticleTypeProps
  subtype: TicketArticleTypeProps
}

export interface TicketArticleTypeFields {
  to: TicketArticleTypeReactiveFieldProps
  cc: TicketArticleTypeReactiveFieldProps
  subject: TicketArticleTypeReactiveFieldProps
  body: TicketArticleTypeReactiveFieldProps
  attachments: TicketArticleTypeReactiveFieldProps
  security: TicketArticleTypeReactiveFieldProps
}

export interface AppSpecificTicketArticleType {
  value: string
  icon: string
  label: string
  buttonLabel: string
  internal: boolean
  view: TicketViewPolicyMap
  fields: Partial<Record<keyof TicketArticleTypeFields, TicketArticleTypeProps>>
  required?: Record<string, boolean>
  options?: Record<string, unknown>
  contentType?: FieldEditorProps['contentType']
  editorMeta?: FieldEditorProps['meta']

  // Whether the article type carries the group email signature (applied by the editor itself).
  signature?: boolean

  // when clicked on type, and type is not selected, or when dialog is opened with this type
  onOpened?(ticket: TicketById, form: FormRef | undefined): void

  onSelected?(ticket: TicketById, form: FormRef | undefined): void

  // when clicked on other type, but this one is selected
  onDeselected?(ticket: TicketById, form: FormRef | undefined): void

  updateForm?(
    formValues: FormSubmitData<TicketFormData | TicketUpdateFormData>,
  ): FormSubmitData<TicketFormData | TicketUpdateFormData>

  performReply?(ticket: TicketById): MaybeRecord<TicketArticleFormValues>
}

export interface TicketArticleType extends Omit<AppSpecificTicketArticleType, 'icon'> {
  apps: AppName[]
  icon: string
}

// inspired by tiptap plugins config
export interface TicketArticleActionPlugin {
  order: number

  addActions?(
    ticket: TicketById,
    article: TicketArticle,
    options: TicketActionAddOptions,
  ): TicketArticleAction[]

  addTypes?(ticket: TicketById, options: TicketTypeAddOptions): TicketArticleType[]
}
