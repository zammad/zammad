// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { OperationQueryResult } from '#shared/types/server/apollo/handler.ts'

import type { AdminListPageConfig } from './types.ts'
import type { AdminListVariables } from './useAdminList.ts'

/**
 * Checks the configuration against the types of its list query, then hands it on untyped,
 *   because the generic list page knows no specific query.
 */
export const defineAdminListConfig = <
  TResult extends OperationQueryResult,
  TVariables extends AdminListVariables,
>(
  config: AdminListPageConfig<TResult, TVariables>,
) => config as unknown as AdminListPageConfig
