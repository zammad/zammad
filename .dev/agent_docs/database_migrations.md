# Database Migrations & Seeds

## Creating a Migration

```bash
rails generate migration IssueNumberShortDescription
```

The generator template automatically includes the `system_init_done` guard
(`return if !Setting.exists?(name: 'system_init_done')`), which skips
data-migration logic on fresh installations where seeds handle setup.
Zammad migrations can include data migrations, not just schema changes.

- Call `Model.reset_column_information` after adding/removing columns
  in the same migration

## Up Only

Migrations in `db/migrate/` only run forward. Write `def up` and nothing
else; `Zammad/MigrationUpOnly` reports `def change`, `def down` and a
migration without `up`:

- No `def change`: on rollback it reverses its schema calls but runs any
  data code in it a second time.
- No `def down`, and no `ActiveRecord::IrreversibleMigration` either. No CI
  job or update path runs a rollback, so nothing would ever test a `down`.
- Migrations copied from a gem or engine (`*.active_storage.rb`) stay as
  shipped, `down` included.
- Addon migrations (`db/addon/<package>/`) keep their `down`: uninstalling a
  package runs them in reverse (`Package::Migration`).

## Schema Changes

When modifying table structure, also update the base migrations
so fresh installations get the same schema (migrations are cumulative,
but base files are the canonical schema source for new installs):

- `db/migrate/20120101000001_create_base.rb`
- `db/migrate/20120101000010_create_ticket.rb`

Conventions:

- Always use `precision: 3` for `datetime`, `timestamp` and `timestamps` columns.
  Rails ignores `limit: 3` on `datetime` and `timestamps` and creates them with a precision of 6
- Specify `type: :integer` for polymorphic references
- Use `id: :integer` in `create_table` calls (Zammad uses integer primary keys, not bigint)
- Add indexes for frequently queried columns

## Settings

New or updated settings must be added in both the migration and the seeds.
See existing examples in `db/seeds/settings.rb` for the correct structure.

`pnpm generate-setting-types` writes `app/frontend/shared/types/config.ts`
from the settings in the development database, not from the seeds. Run the
migration on the development database before regenerating, otherwise the
commit hook and the CI — which builds its database from the seeds —
disagree about the file.

## Data Modelling

- Store a relation between two records when the record is written, passed
  down from the code that knows it. Do not derive it afterwards from
  timestamps or the order of ids: that only holds while nothing runs in
  parallel.
- A column that one feature needs does not go into a table everything
  writes to (`histories`, `tickets`, `users`). Keep it in a table of the
  feature.

## Seeds

Seeds live in `db/seeds/` and use idempotent methods like
`create_if_not_exists` to avoid duplicates. When adding user-facing fields,
also update `db/seeds/object_manager_attributes.rb`.

## Helpers

`MigrationHelper` (`lib/migration_helper.rb`) provides utilities for
renaming custom object attributes and handling reserved SQL words.

## Testing

```bash
rake db:migrate                          # Run the migration
rake db:migrate:redo VERSION=<timestamp> # Run up again, only if up can run twice
```

A migration that ran cannot be undone: without a `down`, `db:rollback` and
`db:migrate:redo` only delete its version row and leave schema and data
changed. A second `up` starts from that state: it raises on its first schema
call, and on data code that expects the old state (a setting found by its
old name, a `create!`). `redo` therefore only suits a data migration whose
`up` can run twice; for any other, restore the old state by hand first.

Data migrations get a spec in `spec/db/migrate/` with `type: :db_migration`
and the `migrate` helper from `spec/support/db_migration.rb`.
