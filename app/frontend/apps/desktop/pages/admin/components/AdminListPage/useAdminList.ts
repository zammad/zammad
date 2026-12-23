// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { refDebounced } from '@vueuse/core'
import { computed, ref } from 'vue'

import { usePagination } from '#shared/composables/usePagination.ts'
import { EnumOrderDirection } from '#shared/graphql/types.ts'
import { QueryHandler } from '#shared/server/apollo/handler/index.ts'
import type {
  OperationQueryFunction,
  OperationQueryResult,
} from '#shared/types/server/apollo/handler.ts'
import { edgesToArray } from '#shared/utils/helpers.ts'

const ADMIN_LIST_PAGE_SIZE = 30

export interface AdminListVariables {
  search?: Maybe<string>
  orderBy?: Maybe<string>
  orderDirection?: Maybe<EnumOrderDirection>
  cursor?: Maybe<string>
  pageSize?: Maybe<number>
}

type AdminListConnection<TNode> = { totalCount: number; edges: { node: TNode }[] }

type AdminListNode<TResult, TKey extends keyof TResult> =
  NonNullable<TResult[TKey]> extends { edges: { node: infer TNode }[] } ? TNode : never

export type AdminListQuery<
  TResult extends OperationQueryResult,
  TVariables extends AdminListVariables,
> = OperationQueryFunction<TResult, TVariables>

/**
 * State of a searchable, sortable and paginated admin list, for any query following the
 *   `Gql::Queries::BaseList` arguments.
 */
export const useAdminList = <
  TResult extends OperationQueryResult,
  TKey extends keyof TResult & string,
>(
  useListQuery: AdminListQuery<TResult, AdminListVariables>,
  resultKey: TKey,
) => {
  type TNode = AdminListNode<TResult, TKey>

  const search = ref('')
  const debouncedSearch = refDebounced(search, 300)
  const orderBy = ref('name')
  const orderDirection = ref(EnumOrderDirection.Ascending)

  const variables = computed<AdminListVariables>(() => ({
    search: debouncedSearch.value || undefined,
    orderBy: orderBy.value,
    orderDirection: orderDirection.value,
    pageSize: ADMIN_LIST_PAGE_SIZE,
  }))

  // A new search or sort keeps the current rows until its answer arrives, like the global search,
  //   so the list does not flash a skeleton on every keystroke.
  const query = new QueryHandler(
    useListQuery({
      variables,
      fetchPolicy: 'cache-and-network',
      keepPreviousResult: true,
    }),
  )

  const result = query.result()
  const isPreviousResult = query.isPreviousResult()
  const connection = computed(
    () => result.value?.[resultKey] as AdminListConnection<TNode> | undefined,
  )

  const items = computed(() => edgesToArray<TNode>(connection.value))
  const totalCount = computed(() => connection.value?.totalCount ?? 0)
  const loading = query.loadingWithoutCachedResult()
  const pagination = usePagination(query, resultKey, ADMIN_LIST_PAGE_SIZE)

  // The kept rows belong to the previous variables: their cursor would page the new list.
  const fetchNextPage = () => {
    if (isPreviousResult.value) return

    return pagination.fetchNextPage()
  }

  const resort = (column: string, direction: EnumOrderDirection) => {
    orderBy.value = column
    orderDirection.value = direction
  }

  const refetch = () => query.refetch({ cursor: null })

  return {
    search,
    orderBy,
    orderDirection,
    items,
    totalCount,
    loading,
    fetchNextPage,
    resort,
    refetch,
  }
}
