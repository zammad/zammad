// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { EntityName } from '#shared/entities/useEntity.ts'
import type { FormUpdaterQuery } from '#shared/graphql/types.ts'
import type { EntityObject } from '#shared/types/entity.ts'
import type { FormUpdaterOptions } from '#shared/types/form.ts'
import type { ObjectLike } from '#shared/types/utils.ts'

import type {
  FormKitClasses,
  FormKitGroupValue,
  FormKitNode,
  FormKitPlugin,
  FormKitSchemaAttributes,
  FormKitSchemaCondition,
  FormKitSchemaNode,
} from '@formkit/core'
import type { FormKitValidationMessages, FormKitValidationRules } from '@formkit/validation'
import type { Except, Primitive, SetOptional, SetRequired } from 'type-fest'
import type { Ref, ShallowRef } from 'vue'

export interface FormFieldAdditionalProps {
  belongsToObjectField?: string

  [index: string]: unknown
}

type SimpleFormFieldValueBase = Primitive | Primitive[] | Record<string, Primitive | Primitive[]>

type SimpleFormFieldValue = SimpleFormFieldValueBase | Record<string, SimpleFormFieldValueBase>

export type FormFieldValue =
  | SimpleFormFieldValue
  | SimpleFormFieldValue[]
  | Record<string, SimpleFormFieldValue>
  | Record<string, SimpleFormFieldValue>[]

export interface FormValues {
  [index: string]: FormFieldValue
}

export type FormSubmitData<TFormValues = FormValues> = FormKitGroupValue & TFormValues

// https://formkit.com/essentials/validation#showing-errors
export enum FormValidationVisibility {
  Blur = 'blur',
  Live = 'live',
  Dirty = 'dirty',
  Submit = 'submit',
}

export type AllowedClasses = string | Record<string, boolean | string> | FormKitClasses

export interface FormSchemaField {
  if?: string
  show?: boolean
  relation?: {
    type: string
  }
  updateFields?: boolean
  triggerFormUpdater?: boolean
  pendingValueUpdate?: boolean
  formUpdaterValueChange?: boolean
  type: string
  name: string
  internal?: boolean
  value?: FormFieldValue
  initialValue?: FormFieldValue
  label?: string
  labelSrOnly?: boolean
  labelPlaceholder?: string
  placeholder?: string
  help?: string
  disabled?: boolean
  required?: boolean
  delay?: number
  errors?: string[]
  hidden?: boolean
  id?: string
  sectionsSchema?: Record<string, Partial<FormKitSchemaNode> | FormKitSchemaCondition>
  // oxlint-disable-next-line no-explicit-any
  validation?: string | Array<[rule: string, ...args: any]>
  validationMessages?: FormKitValidationMessages
  validationVisibility?: Exclude<FormValidationVisibility, FormValidationVisibility.Submit>
  validationRules?: FormKitValidationRules
  config?: Record<string, unknown>
  plugins?: FormKitPlugin[]
  classes?: AllowedClasses
  props?: FormFieldAdditionalProps
  outerClass?: AllowedClasses
  wrapperClass?: AllowedClasses
  labelClass?: AllowedClasses
  prefixClass?: AllowedClasses
  innerClass?: AllowedClasses
  suffixClass?: AllowedClasses
  inputClass?: AllowedClasses
  blockClass?: AllowedClasses
  helpClass?: AllowedClasses
  fieldsetClass?: AllowedClasses
  messagesClass?: AllowedClasses
  messageClass?: AllowedClasses
}

export interface FormSchemaGroupOrList {
  if?: string
  isGroupOrList: boolean
  type: 'group' | 'list'
  name: string
  plugins?: FormKitPlugin[]
}

interface FormSchemaLayoutBase {
  isLayout: boolean
  hidden?: string
}

export interface FormSchemaComponent extends FormSchemaLayoutBase {
  if?: string
  component: string
  props?: {
    [index: string]: unknown
  }
}

export interface FormSchemaDOMElement extends FormSchemaLayoutBase {
  if?: string
  element: string
  attrs?: FormKitSchemaAttributes
}

export interface FormSchemaFieldsForEntityAttributeScreen {
  screen: string
  entity: EntityName
}

export type FormSchemaFieldEntityAttribute = SetRequired<Partial<FormSchemaField>, 'name'> & {
  screen?: string
  entity: EntityName
}

export type FormSchemaLayout = FormSchemaComponent | FormSchemaDOMElement

export type FormSchemaNodeWithChildren = (FormSchemaLayout | FormSchemaGroupOrList) & {
  children:
    | (
        | FormSchemaField
        | FormSchemaFieldEntityAttribute
        | FormSchemaFieldsForEntityAttributeScreen
        | FormSchemaNodeWithChildren
        | string
      )[]
    | string
    | FormKitSchemaCondition
}

export type FormSchemaNode =
  | FormSchemaNodeWithChildren
  | FormSchemaField
  | FormSchemaFieldEntityAttribute
  | FormSchemaFieldsForEntityAttributeScreen
  | string

export interface ReactiveFormSchemaDataField {
  show: boolean
  staticCondition: boolean
  updateFields: boolean
  props: Except<
    SetOptional<FormSchemaField, 'type'>,
    'show' | 'props' | 'updateFields' | 'relation'
  > &
    FormFieldAdditionalProps
}

export interface ReactiveFormSchemData {
  fields: Record<string, ReactiveFormSchemaDataField>
  flags: Record<string, boolean>

  [index: string]: unknown
}

export interface ChangedField {
  name: string
  newValue: FormFieldValue
  oldValue: FormFieldValue
  formUpdaterValueChange?: boolean
}

export type ChangedFieldFunction = {
  (
    name: string,
    callback: (newValue: FormFieldValue, oldValue: FormFieldValue, node: FormKitNode) => void,
  ): void
}

export enum FormHandlerExecution {
  Initial = 'initial',
  InitialSettled = 'initialSettled',
  FieldChange = 'fieldChange',
}

export interface FormHandlerFunctionData {
  formNode: FormKitNode | undefined

  getNodeByName(id: string): FormKitNode | undefined

  findNodeByName(name: string): FormKitNode | undefined

  values: FormValues
  changedField?: ChangedField
  initialEntityObject?: ObjectLike

  formUpdaterData?: FormUpdaterQuery['formUpdater']
}

type UpdateSchemaDataFieldFunction = (
  field: FormSchemaField | SetRequired<Partial<FormSchemaField>, 'name'>,
) => void

export interface FormHandlerFunctionReactivity {
  changeFields: Ref<Record<string, Partial<FormSchemaField>>>
  schemaData: ReactiveFormSchemData
  // This can be used to update the current schema data, but without remembering it inside
  // the changeFields and schemaData objects (which means it's persistent).
  updateSchemaDataField: UpdateSchemaDataFieldFunction
}

export type FormHandlerFunction = (
  execution: FormHandlerExecution,
  reactivity: FormHandlerFunctionReactivity,
  data: FormHandlerFunctionData,
) => void

export interface FormHandler {
  execution: FormHandlerExecution[]
  callback: FormHandlerFunction
}

// With this it's possible to add an own reset handling to the form submit
// and also an finally function after the reset.
// A use case is when you have two groups inside a form but one group is not available
// when you start with the from (e.g. article in ticket context). With the normal reset
// the default initial values will be set with the two groups (when both are active during the submit).
export interface FormOnSubmitFunctionCallbacks {
  reset?: (values: FormSubmitData, nodeValues: FormValues) => void
  finally?: () => void
}

export interface FormResetData {
  values?: FormValues
  object?: EntityObject
}

export interface FormResetOptions {
  /**
   * Should reset dirty fields to new values.
   * @default true
   */
  resetDirty?: boolean
  /**
   * Should reset flags to false.
   * @default true
   */
  resetFlags?: boolean
  groupNode?: FormKitNode
  /**
   * Options for the form updater request which follows the reset.
   */
  formUpdaterOptions?: FormUpdaterOptions
}

export interface FormRef {
  formId: string
  formNode: FormKitNode
  formInitialSettled: boolean
  values: FormValues
  flags: Record<string, boolean>
  updateSchemaDataField: UpdateSchemaDataFieldFunction
  // Resolves once every field has its new value.
  updateChangedFields: (
    changedFields: Record<string, Partial<FormSchemaField>>,
    changesCanTriggerFormUpdater?: boolean,
  ) => Promise<unknown>

  getNodeByName(id: string): FormKitNode | undefined

  findNodeByName(name: string): FormKitNode | undefined

  resetForm(data?: FormResetData, options?: FormResetOptions): void

  triggerFormUpdater(options?: FormUpdaterOptions): void
}

export type FormRefParameter = ShallowRef<FormRef | undefined>

export interface FormStep {
  label: string
  order: number
  errorCount: number
  valid: boolean
  disabled: boolean
  completed: boolean
}

export type FormClass = 'loading'
export type FormClassMap = Record<FormClass, string>

export type FormGroupClass = 'container' | 'help' | 'dirtyMark' | 'bottomMargin'
export type FormGroupClassMap = Record<FormGroupClass, string>

export type FieldLinkClass = 'container' | 'base' | 'link'
export type FieldLinkClassMap = Record<FieldLinkClass, string>

export type FieldEditorClass = {
  actionBar: {
    tableMenuContainer: string
    tableMenuGrid: string
    button: {
      base: string
    }
  }
  input: {
    container: string
    /** Over the bottom padding of the editable element, right below the text. */
    footer: string
  }
  /** The line that shows where a dragged file lands. Without it, the line takes the text colour. */
  dropCursor?: string
  tableMenu: {
    triggerButton: string
  }
  imageHandler: {
    imageButton: string
    selectedImage: string
    resizeFrame: string
  }
}
