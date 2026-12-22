// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { EntityClientAttributes } from '#shared/entities/core/attributes/types/store.ts'
import { EnumObjectManagerObjects } from '#shared/graphql/types.ts'

export const clientAttributes: EntityClientAttributes = {
  name: EnumObjectManagerObjects.Organization,
  attributes: [
    {
      name: 'created_by_id',
      display: __('Created by'),
      dataOption: {
        relation: 'User',
      },
      dataType: 'autocompletion_ajax',
      isStatic: true,
      isInternal: true,
    },
    {
      name: 'created_at',
      display: __('Created at'),
      dataType: 'datetime',
      isStatic: true,
      isInternal: true,
    },
    {
      name: 'updated_by_id',
      display: __('Updated by'),
      dataOption: {
        relation: 'User',
      },
      dataType: 'autocompletion_ajax',
      isStatic: true,
      isInternal: true,
    },
    {
      name: 'updated_at',
      display: __('Updated at'),
      dataType: 'datetime',
      isStatic: true,
      isInternal: true,
    },
    // The ticket sharing selections are no object-manager attributes: the form updater delivers their
    //   data and the forms name their own fields, these only submit them, as ids of their relation.
    {
      name: 'sharing_role_ids',
      display: __('Roles'),
      dataOption: {
        relation: 'Role',
        multiple: true,
      },
      dataType: 'multiselect',
      isStatic: true,
      isInternal: true,
      isFilterable: false,
    },
    {
      name: 'sharing_member_ids',
      display: __('Members'),
      dataOption: {
        relation: 'User',
        multiple: true,
      },
      dataType: 'autocompletion_ajax',
      isStatic: true,
      isInternal: true,
      isFilterable: false,
    },
  ],
}
