// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type {
  FormSchemaField,
  FormSchemaFieldEntityAttribute,
} from '#shared/components/Form/types.ts'
import type { EntityName } from '#shared/entities/useEntity.ts'
import type { EnumFormUpdaterId } from '#shared/graphql/types.ts'
import type {
  OperationMutationFunction,
  OperationQueryResult,
} from '#shared/types/server/apollo/handler.ts'

import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'

import type { AdminListQuery, AdminListVariables } from './useAdminList.ts'

export type AdminListItem = { id: string; [key: string]: unknown }

export type AdminFormScreen = 'create' | 'edit'

export interface AdminListPageConfig<
  TResult extends OperationQueryResult = OperationQueryResult,
  TVariables extends AdminListVariables = AdminListVariables,
> {
  /**
   * Unique per page, names the flyout and the stored column widths.
   */
  name: string
  entity: EntityName
  icon: string
  list: {
    query: AdminListQuery<TResult, TVariables>
    resultKey: keyof TResult & string
    columns: string[]
    /**
     * Fixed widths in pixels, e.g. for flags and numbers; the other columns share the rest.
     */
    columnWidths?: Record<string, number>
  }
  form: {
    addMutation: OperationMutationFunction
    updateMutation: OperationMutationFunction
    /**
     * Fields of entities without object manager attributes, resolved from the entity attributes.
     *   Object manager entities take the fields of their `create` and `edit` screens instead.
     */
    fields?: (screen: AdminFormScreen) => Omit<FormSchemaFieldEntityAttribute, 'entity'>[]
    formUpdaterId?: Record<AdminFormScreen, EnumFormUpdaterId>
    changeFields?: Record<string, Partial<FormSchemaField>>
  }
  /**
   * Enables the delete action.
   */
  delete?: {
    mutation: OperationMutationFunction
    /**
     * Title and action of the confirmation, e.g. "Delete text module".
     */
    title: string
    /**
     * Confirmation question with a `%s` for the name of the record; it says what deleting it changes.
     */
    text: string
    successMessage: string
    errorMessage: string
  }
  /**
   * Values for a new record cloned from an existing one, enables the clone action.
   */
  clone?: (item: AdminListItem) => Record<string, unknown>
  /**
   * Additional row actions, next to edit and clone.
   */
  actions?: MenuItem[]
  /**
   * Introduction to the object, one string per paragraph; it also says what inactive means.
   */
  description?: string[]
  labels: {
    caption: string
    search: string
    new: string
    createTitle: string
    editTitle: string
    createError: string
    updateError: string
    emptyTitle: string
    emptyText: string
  }
}
