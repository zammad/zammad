// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useFragment } from '@vue/apollo-composable'
import { computed, toValue, type MaybeRefOrGetter } from 'vue'

import type { KnowledgeBaseCategoryPolicyFragment } from '#shared/graphql/types.ts'

import { KnowledgeBaseCategoryPolicyFragmentDoc } from '#desktop/entities/knowledge-base/graphql/fragments/knowledgeBaseCategoryPolicy.api.ts'

// What the user may do in a category, as far as the cache already knows it: every listing that
//   shows categories caches their whole policy set, so it is there before the category's own
//   query answers. Undefined without a category id or while the cache holds no policy for it.
export const useKnowledgeBaseCategoryCachedPolicy = (
  categoryId: MaybeRefOrGetter<string | undefined>,
) => {
  const { current: policyState } = useFragment<KnowledgeBaseCategoryPolicyFragment>({
    fragment: KnowledgeBaseCategoryPolicyFragmentDoc,
    from: () => {
      const id = toValue(categoryId)

      return id ? `KnowledgeBaseCategory:${id}` : null
    },
  })

  // `from: null` keeps the last state in vue-apollo 5, so `complete` alone is no gate.
  return computed(() =>
    toValue(categoryId) && policyState.value.complete
      ? policyState.value.result?.policy
      : undefined,
  )
}
