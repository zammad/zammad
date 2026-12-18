# GraphQL Patterns

Knowledge base queries, mutations and subscriptions follow extra rules on top of
these, see `.dev/agent_docs/knowledge_base_patterns.md`.

## Resolver Structure

Resolvers are thin wrappers. Business logic lives in `app/services/service/`:

```ruby
def resolve(...)
  Service::SomeAction.execute(...)
end
```

Their specs follow the same split: the behavior is covered by the service
spec, the GraphQL spec only covers the GraphQL surface — see
`.dev/agent_docs/testing_services_and_graphql.md`.

## Authorization

Multiple layers, applied declaratively:

- `requires_permission('ticket.agent')` — static permission check at resolver level
- `allow_public_access!` — opt-out of authentication
- `allow_foreign_origin_access!` — public, and also served to a cable connection
  from a foreign website (an embedded widget); without it such a connection is
  refused every operation. There is no controller in that context: a mutation
  also needs `skip_csrf_verification!` and cannot use `throttle!`.
- `loads_pundit_method: :update?` — authorize loaded objects via Pundit
  at argument level
- `requires_enabled_setting('some_feature')` /
  `requires_disabled_setting(...)` — feature flag guards

Object-level authorization uses Pundit via `HasPunditAuthorization`
concern on types.

## Auto-Registration

Queries, mutations, and subscriptions are auto-registered — no manual
field registration needed. Just create the class inheriting from the
appropriate base and it will be discovered.

## Custom Relation DSL

Types use custom macros (not standard graphql-ruby):

```ruby
belongs_to :group, Gql::Types::GroupType
has_one :organization, Gql::Types::OrganizationType
```

These automatically set up batch-loaded resolvers and mark fields as
dependent for permission checks.

## Scoped Fields

```ruby
scoped_fields do
  field :some_field, String, null: true
end
```

Fields inside `scoped_fields` are restricted by Pundit FieldScope —
they return `nil` instead of errors when unauthorized. Must be nullable.

## Internal Fields

```ruby
internal_fields do
  field :some_field, String
end
```

Fields inside `internal_fields` are restricted by checking for admin/agent permission.
They return `nil` instead of errors when unauthorized.

## Frontend Composable Generation

`pnpm generate-graphql-api` writes an `.api.ts` file next to every `.graphql`
operation document. `app/frontend/build/vueApolloV5Plugin.js` generates its
composables in the native vue-apollo v5 shape: one options object that
carries the variables (`useUserQuery({ variables, enabled })`).

The generator boots Rails and needs the migrated development database.
Against another one — a `DATABASE_URL` naming a database that does not
exist, for example — the command still succeeds, but enums built from the
loaded models (`EnumTaskbarEntity`) lose values. Run it without such a
`DATABASE_URL`, and check that
`git diff app/frontend/shared/graphql/schema-types.ts` shows only your change.

Besides the document (`UserDocument`) and a result type
(`UserQueryCompositionFunctionResult`), the file exports per operation type:

- query: `useUserQuery(options)` and `useUserLazyQuery(options?)`
- mutation: `useUserAddMutation(options?)`
- subscription: `useCurrentUserUpdatesSubscription(options)`

`options` is required once a query or subscription declares a non-null
variable. It stays optional for a lazy query and a mutation, which can
receive their variables later, through `load()` and `mutate()`.

How to call the composables is described in
`.dev/agent_docs/frontend_patterns.md` ("GraphQL Operations").

## Selecting `id` in Frontend Documents

A document that selects an object of a type with an `id` field also selects
that `id`:

```graphql
organization {
  id
  name
}
```

The Apollo cache stores such an object under `__typename` and `id`, and the
field keeps a reference to it. Without the `id` the object is written inline,
over the reference another query keeps in the same field. That query then
reads incomplete data and refetches, with no error pointing at the document
that caused it.

`pnpm generate-graphql-api` fails when the `id` is missing and names the
document, the line, the field and the type. The `id` counts when the field
selects it directly, through an inline fragment or through a fragment spread,
also from another document. So a fragment may leave it out as long as the
place that uses the fragment selects it. For a union or interface field, every
type the selection has a branch for needs it in a branch that applies to that
type, and a branch on an interface stands for all types it covers. An aliased
`id` does not count, and neither does one behind `@include` or `@skip`.

A type whose objects may be selected without `id` goes on the allow list in
`app/frontend/build/graphqlRequiredIdSelection/allowList.js`, with a comment
that gives the reason. The list takes type names only, there is no exception
for a single document.

The check sees the `.graphql` documents, including the extension documents of
add-ons. An inline `gql` document in a TypeScript or Vue file is not checked,
so select the `id` there on your own.
