// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

// Types whose objects a document may select without `id`. Type names only, no
// exception for a single document, and every entry gives its reason.
const allowedTypeNames = [
  // `AI::Analytics::Run#usage_by` resolves it as a hash without `id`.
  'AIAnalyticsUsage',
  // `systemImportState` resolves it as a hash without `id` for errors and OTRS imports.
  'ImportJob',
]

module.exports = { allowedTypeNames }
