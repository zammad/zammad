// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useSectionTabs } from '#desktop/composables/useSectionTabs.ts'

import {
  personalSettingCategories,
  personalSettingItems,
} from '../views/PersonalSetting/plugins/index.ts'

export const usePersonalSettingTabs = () =>
  useSectionTabs(() =>
    personalSettingCategories.flatMap((category) => personalSettingItems[category.label] || []),
  )
