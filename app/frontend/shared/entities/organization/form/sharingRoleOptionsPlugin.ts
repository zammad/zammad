// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { FormKitNode } from '@formkit/core'

export const sharingRoleOptionsPlugin =
  <Option extends { label: string }>(
    withMemberCount: (option: Option, memberCount: number) => Option,
  ) =>
  (node: FormKitNode) => {
    const withMemberCounts = (options: (Option & { memberCount?: number })[]) =>
      options.map(({ memberCount, ...option }) =>
        memberCount === undefined ? option : withMemberCount(option as Option, memberCount),
      )

    node.hook.prop(({ prop, value }, next) => {
      if (prop === 'options' && Array.isArray(value)) value = withMemberCounts(value)

      return next({ prop, value })
    })

    // The form updater can set the options before the plugin is installed.
    if (Array.isArray(node.props.options)) node.props.options = [...node.props.options]
  }
