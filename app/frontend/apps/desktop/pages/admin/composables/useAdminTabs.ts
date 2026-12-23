// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useSectionTabs } from '#desktop/composables/useSectionTabs.ts'
import { adminPlugins } from '#desktop/pages/admin/views/Admin/plugins/index.ts'

export const useAdminTabs = () => useSectionTabs(() => adminPlugins)
