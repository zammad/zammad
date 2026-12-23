// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { EntityClientAttributes } from '#shared/entities/core/attributes/types/store.ts'

export const clientAttributes: EntityClientAttributes = {
  name: 'TextModule',
  attributes: [
    {
      name: 'name',
      display: __('Name'),
      dataType: 'input',
      dataOption: { type: 'text', maxlength: 100 },
      isInternal: true,
    },
    {
      name: 'keywords',
      display: __('Keywords'),
      dataType: 'input',
      dataOption: { type: 'text', maxlength: 100 },
      isInternal: true,
    },
    {
      name: 'content',
      display: __('Content'),
      dataType: 'richtext',
      dataOption: { maxlength: 2000 },
      isInternal: true,
    },
    {
      name: 'group_ids',
      display: __('Groups'),
      dataType: 'multi_tree_select',
      dataOption: { relation: 'Group' },
      isInternal: true,
    },
    {
      name: 'note',
      display: __('Note'),
      dataType: 'richtext',
      dataOption: { maxlength: 250 },
      isInternal: true,
    },
    {
      name: 'active',
      display: __('Active'),
      dataType: 'active',
      dataOption: { default: true },
      isInternal: true,
    },
    {
      name: 'updated_at',
      display: __('Updated at'),
      dataType: 'datetime',
      isStatic: true,
      isInternal: true,
    },
  ],
}
