// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { useSectionBreadcrumb } from '#desktop/composables/useSectionBreadcrumb.ts'
import { adminPlugins } from '#desktop/pages/admin/views/Admin/plugins/index.ts'

export const useAdminBreadcrumb = () => useSectionBreadcrumb(adminPlugins, 'gear')
