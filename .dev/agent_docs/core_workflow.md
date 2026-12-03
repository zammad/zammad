# Core Workflow Engine

Core Workflow decides, for one form of one object, which fields are shown,
mandatory, read-only, which options a field offers and which values get set.
The engine lives in `app/models/core_workflow/`; it is pure backend logic and
is shared by the legacy frontend, the new stack and the model validation.

Read this before changing anything under `app/models/core_workflow/`, a
`CoreWorkflow::Custom::*` module, or form code that sends or applies a Core
Workflow result, and also before analysing why a form behaves the way it does
(a field is hidden, flashes, loses its value, a workflow "does not match").
Small changes here have wide effects: every form request of every object runs
through the same few methods.

## Who calls it

All callers end in `CoreWorkflow.perform(payload:, user:, ...)`:

- Legacy frontend, while the form is used: websocket event
  `lib/sessions/event/core_workflow.rb`, with `POST /api/v1/core_workflows/perform`
  as fallback. Client side: `App.FormHandlerCoreWorkflow`.
- Legacy frontend, first render of a ticket form: `Ticket::ScreenOptions` ships a
  result inside `form_meta`, so the first state needs no extra request.
- New stack: `FormUpdater::Concerns::ChecksCoreWorkflow` (`form_updater: true`),
  mapped onto form fields by `FormUpdater::CoreWorkflow.perform_mapping`.
- Saving a record: `ChecksCoreWorkflow#validate_workflows` (model concern). Runs
  only when `record.screen` is set and a current user exists. It rejects a
  changed value outside `restrict_values` and an empty mandatory field that is
  visible. `request_id` is `ChecksCoreWorkflow.validate_workflows` there.
- `CoreWorkflow.matches_selector?` checks one selector without running workflows.

The payload:

```ruby
{
  'event'                  => 'core_workflow',
  'request_id'             => 'default',
  'class_name'             => 'Ticket',
  'screen'                 => 'edit',          # create_middle, edit, overview_bulk, ...
  'params'                 => { 'id' => 5, 'group_id' => '2', ... },
  'last_changed_attribute' => 'state_id',      # only for "just changed" operators
}
```

`params` is the form state. `params['id']` is what makes the request an edit of
an existing record.

## The objects a condition can look at (`CoreWorkflow::Attributes`)

| Reader          | Content                                                              |
| --------------- | -------------------------------------------------------------------- |
| `saved_only`    | The record from the database (`params['id']`), `nil` on create.      |
| `selected_only` | A new, unsaved object built from the params alone.                   |
| `selected`      | On edit: the saved record overwritten with the params. On create: `selected_only`. |
| `saved`         | `saved_only`, or a new empty object on create.                       |

The overwrite in `selected` is per key: only a key that is **present** in the
params and is a known attribute of the object replaces the saved value. A key
that is missing keeps the saved value. A key that is present but blank
overwrites it with blank (for `owner_id` a blank becomes `1`).

Workflow conditions map onto these readers:

- "Saved conditions" (`condition_saved`) are checked against `saved`.
- "Selected conditions" (`condition_selected`) are checked against `selected`.

So a selected condition already falls back to the database value for a field the
form does not send. Anything that writes a value into `params` during the run
removes that fallback for the field.

## One run (`CoreWorkflow::Result#run`)

1. `set_default` builds the starting result from the object manager attributes of
   the screen:
   - `visibility`: `show`, or `remove` when the screen configuration does not
     show the attribute (`shown: false`).
   - `mandatory` from the screen configuration (`required` / `null`).
   - `readonly`: always `false`; only a workflow (`set_readonly`) changes it.
   - `restrict_values`: the available options of every attribute that has
     options, a relation (`CoreWorkflow::Attributes::<Relation>`, e.g. groups by
     permission, owners by selected group, states by type) or a screen filter.
     Applied through the `set_fixed_to` backend with `skip_rerun: true`.
   - `auto_select` + `hide` for attributes with `only_shown_if_selectable`.
   - `select`, `fill_in`, `matched_workflows`, `rerun_count` are carried over
     from the previous pass.
2. The active workflows of the object run in `priority, id` order. A workflow
   applies when the object, the screen (`preferences.screen`), the saved
   condition and the selected condition all match. Its `perform` entries run
   through `CoreWorkflow::Result::<Operator>`, then its custom modules
   (`perform['custom.module']['execute']`) run. `stop_after_match` ends the loop.
3. `consider_rerun`: when a backend called `set_rerun`, the whole run starts
   again from step 1 with the **changed params**. This repeats up to
   `MAX_RERUN` (25) times and stops early when the last three results are not
   all different (`rerun_loop?`).
4. Without `form_updater`, `filter_restrict_values` drops the `restrict_values`
   of plain option fields no workflow touched; relation and filter fields are
   always returned.

Reruns are how one decision feeds the next: a workflow selects a group, the
rerun computes the owners of that group, a later workflow reacts to it. The
payload params are the working memory of the run; `payload_backup` keeps the
original request.

## Visibility has three states

- `show`: field is in the form.
- `hide`: field is invisible but stays in the form; its value is still sent and
  saved.
- `remove`: field is taken out of the form; its value is **not** part of the
  params any more and is not saved. The legacy form skips `.is-removed` fields
  when it collects the params.

A field that is not shown by its screen configuration starts as `remove`. A
workflow can `show` it, but until the frontend has applied that result, and in
every request built while it is removed, its key is missing from the params.

## Result backends (`CoreWorkflow::Result::*`)

| Operator                                   | Effect                                                         |
| ------------------------------------------ | -------------------------------------------------------------- |
| `show`, `hide`, `remove`                   | Set `visibility`.                                              |
| `set_mandatory`, `set_optional`            | Set `mandatory`.                                               |
| `set_readonly`, `unset_readonly`           | Set `readonly`.                                                |
| `set_fixed_to`, `remove_option`            | Narrow `restrict_values`, then clean up the param value.       |
| `add_option`                               | Widen `restrict_values`, then restore the requested param value if it is allowed again. |
| `select`, `auto_select`                    | Write `result[:select]` **and** the param, request a rerun.    |
| `fill_in`, `fill_in_empty`                 | Write `result[:fill_in]` **and** the param, request a rerun.   |

Things that are easy to get wrong:

- `set_fixed_to` narrows an existing restriction (intersection); it does not
  replace it. `add_option` is the only way to widen it.
- The saved value of a field is added back to its options (`values_empty`,
  `SetFixedTo#config_value`, `RemoveOption#config_value` via
  `Backend#saved_value`) as long as the field was not changed in the form. A
  ticket keeps a value that is no longer selectable for new tickets.
- The ticket owner is the exception (`saved_attribute_value`): a saved owner who
  is no longer available is not added back and gets cleared.
- `select` and `fill_in` skip when the param already has the value or the result
  already carries it; that is what ends the rerun chain.

## Param clean-up after an option restriction (`BaseOption`)

After `set_fixed_to` / `remove_option`, `remove_excluded_param_values` makes the
param agree with the options:

- Multi value: values outside the options are dropped.
- Single value outside the options: replaced by the relation default or the
  attribute default (create screens only), otherwise by the **first option**.
- Both request a rerun.

A missing param is `nil`, compared as `''`. It therefore counts as excluded
unless the options contain the empty option (`nulloption`). For a field that is
missing from the params this replacement would overrule the saved value in
`selected` (see above). The clean-up therefore has to leave a missing key alone
when the saved value of the object is part of the options (#6634). `FillInEmpty`
follows the same rule for removed fields (#5011).

Rule of thumb: **a missing key means "the form does not know this field", a
present key means "the user sees this value"**. Never treat the two alike, and
never make a result depend on which option happens to be first.

## Custom modules (`CoreWorkflow::Custom::*`)

Subclasses of `CoreWorkflow::Custom::Backend`, referenced by class name from a
workflow. As a condition (`match all modules`, ...) the engine calls
`saved_attribute_match?` / `selected_attribute_match?`; as an action it calls
`perform`, which uses `result(backend, field, value)` to run the same result
backends. The seeded `base - ...` workflows (`db/seeds/core_workflow.rb`,
`changeable: false`) are built this way, e.g. `PendingTime`.

## Analysing unexpected form behaviour

Do not reason from the workflow configuration alone; look at the request.

1. Capture the real payload of the failing moment (legacy: the `core_workflow`
   websocket frame or the `core_workflows/perform` request; new stack: the form
   updater request). Note which keys `params` contains and which are
   **missing**, and the `screen`.
2. Replay exactly that payload with `CoreWorkflow.perform(payload:, user:)` in
   a console. If the result is already wrong there, it is an engine or
   configuration question and the frontend is out of the picture.
3. Compare `matched_workflows` and `rerun_count` with the expectation. For a
   workflow that should have matched, check its conditions against
   `attributes.saved_only` and `attributes.selected` after the run: a value in
   `selected` that is neither the saved one nor the one from the request was
   written by a backend during the run.
4. Only when the replay is correct, look at the frontend: an outdated first
   result, a result applied in the wrong order, a field re-rendered after save.

"Works for one value but not for another" and "works after toggling the field
once" both point at a missing key combined with an option order, not at the
stored data.

## Existing behaviour is a contract

Customer systems run hundreds of Core Workflows (400 on one system is not
unusual) that build on each other through priorities, reruns and
`stop_after_match`. Their admins tuned them against the engine as it behaves
today, including its quirks. A change in engine behaviour can therefore break
many forms on many systems at once, and nobody can review those
configurations beforehand.

- Treat every observable result of the engine as a contract: visibility,
  mandatory, read-only, options, selected and filled-in values, the matched
  workflows and the order they run in.
- **An existing spec that has to be adjusted is the warning sign.** It almost
  always means a breaking change. Stop, do not adjust the expectation, and
  clarify first whether the change is wanted at all.
- A fix should only make existing specs pass plus new ones. Narrow it to the
  broken case (e.g. "key missing **and** saved value still allowed") instead of
  changing a general rule.
- When a behaviour change is really intended, it needs an explicit decision, an
  entry in `BREAKING_CHANGES.md` and usually no backport to stable.
- Prefer leaving a harmless quirk alone over "cleaning it up"; mention it
  instead of fixing it on the side.

## Checklist for a change

- No existing spec expectation changes (see above).
- Decide for each case whether the field key is missing, blank or set, on a
  create screen and on an edit screen. Write a spec for each one you rely on.
- Check what the change does to reruns: does a param get written that was
  untouched before, does `select`/`fill_in` still come to rest.
- Ticket owner options depend on the group in the **params**
  (`selected_only.group_id`); without it the owner options are only `['']`.
- Relation option lists come from the database without a guaranteed order; a
  spec must not depend on which agent or group is first by accident.
- Specs: `spec/models/core_workflow/` with the shared context
  `with core workflow base` (`base.rb`); override `payload` and
  `additional_ticket_attributes`. Form updater and legacy system specs cover the
  frontend side.
- The websocket server does not reload code. After a backend change restart it
  before testing the legacy form in the browser.
