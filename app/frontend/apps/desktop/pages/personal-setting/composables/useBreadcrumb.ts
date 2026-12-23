// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useSectionBreadcrumb } from '#desktop/composables/useSectionBreadcrumb.ts'

import { personalSettingItems } from '../views/PersonalSetting/plugins/index.ts'

export const useBreadcrumb = () => useSectionBreadcrumb(Object.values(personalSettingItems).flat())
