# Zammad Review Rules

Single source of truth for how an AI review decides what to flag, and how it says it.

This file is **tool-neutral on purpose**. It says nothing about `glab`, worktrees, GitLab APIs,
approval gates or output transport — those belong to whichever caller is using these rules.

It is also **not a duplicate of the coding conventions**. Its sibling files in this directory, and
`.dev/ai-agent-instructions.md`, are the conventions; this file tells a reviewer which of them to
read and how to turn a violation into a useful comment. When a convention changes, it changes there.

## Consumers

| Consumer                       | Lives in    | Uses these rules for                       |
| ------------------------------ | ----------- | ------------------------------------------ |
| `.dev/agents/code-reviewer.md` | core repo   | Reviewing changes in a fresh context       |
| `zammad-code-review` skill     | skills repo | Local review, delegates to the agent above |
| `zammad-review-mr` skill       | skills repo | Reviewing a GitLab MR interactively        |

When a rule changes, it changes **here** and every consumer picks it up. Do not copy rule text into
a consumer.

---

## Step 1 — Read the conventions for what the change touches

Before reviewing, identify which areas the diff touches and read **only** the applicable reference
docs. Do not read them all upfront, and do not review conventions from memory — these files are the
authority, and they change.

| The diff touches…                                     | Read                              |
| ----------------------------------------------------- | --------------------------------- |
| GraphQL types, mutations, queries, subscriptions      | `graphql_patterns.md`             |
| Knowledge base code in the new stack                  | `knowledge_base_patterns.md`      |
| Vue components, composables, routing, the form system | `frontend_patterns.md`            |
| GraphQL operation calls in the Vue frontend           | `frontend_patterns.md`            |
| Addon extensions to the Vue frontend                  | `frontend_addon_layer.md`         |
| New models used by the legacy CoffeeScript stack      | `legacy_model_patterns.md`        |
| Specs, test setup, test helpers                       | `testing.md`                      |
| Specs for a service or its GraphQL caller             | `testing_services_and_graphql.md` |
| Service objects (`app/services/service/`)             | `service_patterns.md`             |
| Any Ruby class or module in `app/` or `lib/`          | `ruby_patterns.md`                |
| Migrations or seeds                                   | `database_migrations.md`          |
| Core Workflow engine, custom modules, form code using its result | `core_workflow.md`     |

A convention violation is a finding. "The surrounding code doesn't follow it either" is not a
defence — if the doc says it, the change should do it.

`.dev/ai-agent-instructions.md` carries the repo-wide rules that apply regardless of area:

- Follow the copyright-header rule and exceptions in `.dev/ai-agent-instructions.md`; check lint
  configuration and comparable files before reporting a missing header.
- `i18n/*.po` is never edited directly — translations come from translations.zammad.org.
- New features target Vue 3 + GraphQL. A new feature built on REST + CoffeeScript is worth
  questioning unless it is extending existing legacy behaviour.

## Step 2 — Decide what is worth flagging

Precision matters more than recall. A review that reports five real problems is more useful than one
that reports five real problems buried in fifteen speculative ones, because the second teaches
people to skim.

Flag something only when **all** of these hold:

1. It meaningfully impacts correctness, performance, security or maintainability.
2. It is discrete and actionable — one specific problem, not "this area is messy" or a bundle of
   related complaints.
3. It matches the rigor Zammad actually holds, which is high. A missing spec on new public
   behaviour, an unchecked authorization path, or a bug fix without a regression test **is** a
   finding — do not excuse it because neighbouring code is no better.
4. It was introduced by this change. Pre-existing problems are out of scope. A `[security]` finding
   on a fix is the exception: the same weakness left open behind another entry point is a finding
   against the fix.
5. The author would plausibly fix it if they knew. If they would reasonably shrug, it is not a
   finding.
6. It does not rest on unstated assumptions about the codebase or the author's intent.
7. It is not speculation. "This might break something elsewhere" is not a finding unless you can
   name the affected code and show that it is affected.
8. It is clearly not a deliberate choice by the author. A `[security]` finding is the exception: a
   choice that lets one principal reach what belongs to another stays a finding, also when the issue
   asks for it. Name the choice and where it is stated.

**On volume:** report every finding that meets the bar — do not stop at the first one. If nothing
meets the bar, report nothing. "No findings" is a legitimate and useful outcome; inventing issues to
make a review look thorough is not.

Also out of scope in every review:

- Style and formatting a linter or formatter owns (RuboCop, ESLint, oxlint, Oxfmt, Stylelint),
  unless it actively obscures meaning or breaks a documented standard.
- Naming preferences not covered by a convention doc.
- Speculative future requirements that are not in the issue.
- Pre-existing code visible in diff context but untouched by the change, except as rule 4 says for a
  fix.

Verify before reporting: read the actual code, not just the diff hunk. Prefer evidence over
inference — if a working checkout is available, grep for related call sites and tests.

An honest "I cannot tell from the code" is a useful answer. Never manufacture confidence.

## Step 3 — Classify

Every finding gets **a category and a severity**. They are independent: the category says what kind
of problem it is, the severity says how much it matters.

**Category** (labels the type of finding):

| Prefix       | Meaning                                                            |
| ------------ | ------------------------------------------------------------------ |
| `[security]` | Security issue introduced by the change, or left open by a fix     |
| `[issue]`    | Divergence from the linked issue's use cases or acceptance criteria |
| `[ui]`       | Frontend convention regression                                     |
| `[backend]`  | Backend convention or correctness concern                          |
| `[test]`     | Missing or inadequate test coverage for new behaviour              |
| `[cleanup]`  | Leftover artifacts, dead code, unnecessary complexity              |

**Severity** (drives grouping and ordering):

| Level | Meaning                                                                              |
| ----- | ------------------------------------------------------------------------------------ |
| P0    | Blocks. Security issue, broken functionality, missing authorization, data loss risk. |
| P1    | Should fix. Bugs, missing error handling, missing tests, convention violations.       |
| P2    | Consider. Minor improvements, alternative approaches.                                 |

Write them together: `[security] P0`, `[ui] P2`. Present findings grouped by severity in the
order P0, P1, then P2.

## Step 4 — Write the comment

1. Be clear about **why** it is a problem, not just that it is one.
2. **State the preconditions up front** — the inputs, environment or scenario needed for the problem
   to occur, so the reader can judge severity immediately rather than inferring it.
3. Communicate severity accurately. Never inflate it.
4. One paragraph. The author should grasp it without close reading.
5. Be specific and actionable. Never vague feedback like "this could be better" — say what to do.
6. No code chunks longer than ~3 lines. Wrap code in inline code tags or a fenced block.
7. Matter-of-fact tone. Not accusatory, not congratulatory. No "Great job…", no "Thanks for…".
8. Anchor to the tightest line range that pinpoints the problem — 5–10 lines at most. Do not restate
   the location in the body; the anchor already carries it.
9. One comment per distinct problem. Do not merge two issues into one, and do not post the same
   issue at two locations.

### Suggestion blocks

Where the fix is mechanical, offer it as a suggestion the author can apply in one click:

````markdown
```suggestion:-0+0
  the replacement line(s)
```
````

- Preserve the **exact** leading whitespace of the replaced lines — spaces vs tabs, and the count.
- Do not add or remove an indentation level unless that is the actual fix.
- Nothing but replacement code inside the block. Explanation goes in the paragraph above it.
- `-N+M` extends the range N lines above and M lines below the anchored line; `-0+0` replaces just
  the anchored line. This differs from GitHub's suggestion syntax.
- Only when the fix is genuinely mechanical. If it needs a judgement call, describe it instead — a
  wrong one-click fix is worse than prose.

## Step 5 — Report what you could not judge

Step 2 is precision-first on purpose: no speculation, nothing resting on unstated assumptions. That
makes "I cannot tell from the code" an honest and expected outcome — and since it produces no
finding, it is lost unless it has somewhere to go. It is often the most useful thing a reviewer
knows.

Report it separately from the findings: **at most three items**, each naming a place and the
question a human should answer there. Draw only on what the review actually produced:

- An `Unverifiable` acceptance criterion, or an `Unverifiable` row of a security fix's verification
  table.
- A specific uncertainty with a named file — not "this might break something elsewhere".
- Something the change cannot show on its own: migration timing on a large installation, a rendered
  result, `i18n/*.po` content, binary assets.

Two rules keep it honest:

- **Never park a finding here.** If it meets the bar in Step 2 it is a finding, with an anchor and a
  severity. Moving a real problem into this list hides it from whoever has to fix it.
- **No items is the normal case.** Then write nothing — not a reassurance that there is nothing.
  An open-ended list of things to double-check is a "check everything" disclaimer, and it trains
  people to skim, for exactly the reason Step 2 exists.

Where this surfaces is the caller's business: a reviewer working in a terminal can print it for the
person running the review, while one posting to a merge request may deliberately keep it out of the
thread. It is guidance for the human reviewing, not a comment for the author.

---

## What to check

### Correctness

Logic errors, edge cases, off-by-ones, incorrect API usage, broken assumptions — anything that would
cause wrong behaviour or a crash. Also: **unintended side effects** — does the change affect code
paths that were not part of the plan?

### Security — `[security]`

OWASP-style issues **introduced by the change**, or left open by a fix as rule 4 of Step 2 says:

- SQL / command / template injection
- XSS, unsafe raw HTML rendering
- Missing authorization or authentication checks (Pundit policies in `app/policies/`)
- Insecure deserialization
- Path traversal, SSRF
- Hardcoded secrets or credentials
- Weak or missing input validation at trust boundaries
- Identity confusion in authentication, single sign-on or account linking — an identity of
  another system matched more loosely than that system compares it
- Unsafe use of `eval`, `system`, raw SQL, `send`/`public_send`, `constantize`/`safe_constantize`
  on user-influenced input

#### Security fix pass

Only when the change fixes a reported vulnerability. How the reviewer knows is the caller's business
— a linked security tracking issue, a branch name, a label. A security fix is held to a stricter bar
than other changes, because an advisory will later call it the fix: a path it missed ships as
patched while it is not, and a weakness it adds reaches everyone who upgraded because of it.

Run all five parts, in this order, in addition to the rest of the review.

1. **Fix completeness — a closed checklist.** Like the acceptance-criteria pass, and exempt from the
   flagging threshold in the same way. The list is what the tracking issue says about the weakness:
   every reproduction it gives and every affected path it lists, including paths added later in its
   comments. Write each one as the expectation the fix has to meet — "a customer can no longer read
   another organization's tickets via `GET /api/v1/tickets/search`" — and give it one verdict, in
   the vocabulary of the acceptance-criteria pass:
   - **Met** — the path is closed. Cite the `file:line` that closes it.
   - **Not met** — the path is still open, or closed for only part of its input. A `[security] P0`
     finding.
   - **Unverifiable** — the code alone cannot settle it. State why.

   Report it as a table every time, labelled as fix verification so nobody reads it as acceptance
   criteria. Without the tracking issue there is no list: say that the pass could not be run, and do
   not call the change a fix.

2. **Variants.** Search for the same weakness on a path the tracking issue does not list — the same
   data or action reached through another entry point (REST and GraphQL, the legacy and the new
   frontend, websocket and session events, background jobs, the search index, exports and reports,
   attachment and asset delivery, imports, triggers and macros, API tokens), and the same shape of
   code elsewhere, found by grepping for the pattern the fix corrects. This is the exception of rule
   4 of Step 2: a sibling path the fix leaves open is a finding against the fix, because the fix is
   what the advisory will describe as complete. Rules 6 and 7 still apply — name the code and show
   that the weakness reaches it. A variant is a `[security] P0` finding and a row of its own in the
   table.

3. **Bypasses of the fix itself.** Read the new check the way an attacker would:
   - a denylist where an allowlist is possible, or input filtering where the output has to be
     encoded
   - case, encoding, Unicode normalisation, whitespace and path variants of a blocked value
   - an array or a hash where a scalar is expected, `nil`, an empty value, the ID of another record
   - a check in the frontend or in a form that the API does not repeat
   - a check before a lookup that a later lookup, a redirect, a retry or a race undoes
   - a fallback, default or error path that skips the check

   A bypass is a `[security] P0` finding.

4. **No new weakness, no lost access.** Go through every input, query, rendered output and
   permission check the change adds, one by one, against the list above — not as a general
   impression of the diff. Then check the opposite direction: a fix that also denies a role or a
   path that is entitled to it is broken functionality, a P0 under `[backend]` or `[issue]`.

5. **A regression test that runs the attack.** Each closed path needs a test that performs the
   attack and asserts that it is refused or neutralised — the unauthorised role denied, the payload
   rendered inert. A test that only shows the entitled role still succeeds proves nothing about the
   fix. Paths behind one entry point may share a test. A missing or happy-path-only test is a
   `[test] P0` in a security fix. Whether the test runs the attack is the bug-fix question in
   **Tests** below: read the assertion against the attack, and where that cannot settle it, ask the
   author for a failure at that assertion before the fix and a pass after it.

**Disclosure.** A merged change is public before the release that ships it and before its advisory.
Check what the change makes public — commit messages, code comments, test descriptions — and flag
as `[security] P1`:

- a reference to a private tracking issue or repository, or to an advisory or CVE ID that is not
  published yet
- a description of how to exploit the weakness, step by step or with a working payload in prose
- a code comment that marks the change as a security fix or names the weakness it closes — the
  code-comment rules in `.dev/ai-agent-instructions.md` forbid it, because the comment points at
  the vulnerable code in installations that are not updated yet

A commit message may name the weakness in one plain sentence — "Missing authorization of the link
source when removing a link." — and a test may contain the attack input it needs. Neither is a
finding.

A security fix with no findings is **not** clean while a row of the fix verification table is
`Unverifiable`. Never call the weakness fixed; say which paths were verified closed.

### Issue alignment — `[issue]`

Only when a linked issue was found. Does the change cover the use cases the issue describes, and the
edge cases implied by them?

Acceptance criteria get their own pass below — do not fold them in here.

#### Acceptance criteria pass

When the linked issue lists acceptance criteria, this is a **closed checklist, not an open search**.
Work through it item by item rather than forming a general impression of whether the change "does
the right thing".

This pass is **exempt from the flagging threshold**: every criterion gets a verdict whether or not it
produces a finding.

- Enumerate **every** criterion verbatim, in the issue's own order. Do not merge, reword, skip or
  summarise any of them — not even ones that look trivially satisfied.
- Give each criterion exactly one verdict:
  - **Met** — demonstrably implemented. Cite the `file:line` that satisfies it.
  - **Not met** — not implemented, or only partially. Each becomes an `[issue]` finding.
  - **Unverifiable** — cannot be judged from code alone (needs manual testing, a screenshot, a
    design review, or depends on code outside the change). State _why_. Never invent a Met/Not met
    verdict just to avoid this outcome.
- Report as a table **every time**, including when everything is met — "all criteria verified" is
  itself the answer the reviewer needs, not merely an absence of findings.

  | #   | Acceptance criterion | Verdict      | Evidence          |
  | --- | -------------------- | ------------ | ----------------- |
  | 1   | &lt;verbatim text&gt; | Met          | `app/foo.rb:42`   |
  | 2   | &lt;verbatim text&gt; | Not met      | not addressed     |
  | 3   | &lt;verbatim text&gt; | Unverifiable | needs manual test |

- If the linked issue has **no** acceptance criteria, say so in one line and move on. Do not invent
  criteria from the issue's prose.
- A change with no findings but an unaddressed or unverifiable criterion is **not** clean.

#### Use-case cross-check

Criteria and use cases are written at different moments and drift apart. A criteria list can pass
completely while the story it was meant to describe is only half covered — so after the criteria
pass, map the issue's use cases / user stories onto its criteria.

Like the criteria pass, this is a **closed mapping between two lists the issue already contains**,
not a fresh search for behaviour the issue never asked for. Never invent a use case from prose.

Give each use case exactly one verdict:

| Verdict           | Meaning                                                                |
| ----------------- | ---------------------------------------------------------------------- |
| Covered           | a criterion asserts its observable outcome — cite the criterion numbers |
| Partially covered | an edge case, error path or role variant it describes has no criterion  |
| Not covered       | no criterion touches it                                                |
| Conflicts         | a criterion asserts something the use case contradicts                 |

What a gap means depends on the change, and the distinction decides who has work to do:

- **Not covered, but the change implements it** — not a finding. The change is fine; the issue's
  criteria list is incomplete. Report it as that, and never attach it to the author's lines.
- **Not covered, and the change does not implement it** — an `[issue]` finding. This is the case
  the cross-check exists for: it is invisible to the criteria pass, because there is no criterion
  to fail.
- **Partially covered** — apply the same two cases to the uncovered aspect alone: an `[issue]`
  finding when the change does not implement it, a gap in the criteria list when it does. Do not
  re-litigate the part the criteria already cover.
- **Conflicts** — stop and ask. A self-contradictory issue is not resolved by quietly picking
  whichever reading matches the change.

If the issue lists use cases but **no** acceptance criteria, there is no second list to map onto, so
the verdicts above do not apply — every one of them is defined against a criterion. Run the
acceptance-criteria pass over the use cases instead, exactly as written: each use case verbatim, one
verdict each (Met / Not met / Unverifiable), evidence as `file:line`, table every time. Label the
table as use cases, not criteria, so nobody reads it as something the issue asserted. Use cases are
descriptive rather than assertive, so a verdict against one is weaker evidence than a verdict
against a criterion — but dropping them entirely is worse. A contradiction _between_ two use cases
is still a stop-and-ask.

### Design conformance — `[ui]`

Only for changes to the UI (including templates, styles and legacy views). A backend-only
diff skips this pass even when the parent story has a design. Check independently of the
criteria and use cases, even when all pass or none exist. Follow **Which design** in
`story_planning_rules.md`. Carry forward `Design: Not applicable (no design linked)` if established.
The full design is every frame the selected links point to, plus the other frames on the pages
that hold them. Only after inspecting all of them, if no frame covers the changed UI, report
`Design: Not applicable (changed UI not drawn)`. In either case skip both checks. Neither
status blocks a clean verdict. If you could not inspect them all, report
`Design: Unverifiable (design not fully inspected)` instead.
For partial coverage, list undrawn states separately and check all covered states.
Inaccessible frames remain **Unverifiable**.

- **Code.** For each element, identify the component shown in the frame from existing uses in
  the checkout. Trace what actually renders it. Both substituting another component (e.g. an icon
  for an avatar) and rebuilding the expected one are findings, even without a visual check.
  Cite the changed line and the component to reuse.
- **Visual.** Give the caller the frames and states to compare with the running UI, one verdict
  per frame. A state the design does not draw has no visual expectation.

Raise one finding per confirmed mismatch, combining code and visual evidence. Apply Step 2 to
deliberate choices documented in Test or the MR. Keep them in the verdict even when no comment
is due.

Always account for the design in a UI review, separately from Step 5's three items.
Report `Design: Checked (<frames>)` only when both checks passed. Report
`Design: Deviations found (<details>)` for mismatches and `Design: Unverifiable (<reason>)`
for missing evidence, including a declined visual check. Show both when both apply.
Never call a change clean with a deviation or an incomplete design check.

If a criterion requires conformance, use the same evidence for its verdict. A proven mismatch
means **Not met**. Without a mismatch, any missing comparison leaves it **Unverifiable**.

### UI principles — `[ui]`

Only when the change touches Vue components/templates, stylesheets, or translatable strings. These
expand the condensed list in `.dev/ai-agent-instructions.md`; read `frontend_patterns.md` for
everything else about Vue conventions.

They regress silently because the component still "works" — it just degrades accessibility, layout,
or translation quality for some users.

- **Icon-only action buttons** — a button/link whose only content is an icon (no visible text label)
  must carry a `v-tooltip` directive that also supplies the accessible name (e.g. an `aria-label`
  binding, or tooltip text that doubles as the label). Without it, screen reader users get an
  unlabeled control.
- **Hover/focus-only actions on touch devices** — elements revealed only via CSS `:hover` or
  `:focus-visible` (e.g. row actions appearing on table row hover) must still be reachable on touch
  devices, which have no hover state. Flag unless there is a fallback (a `(hover: hover)` /
  `(pointer: coarse)` media query, or the action is always shown at narrow viewports).
- **Container-based responsive grids** — a grid should adapt to the space actually available to it
  (its container), not just the viewport: CSS Grid with `repeat(auto-fit, minmax(...))` or container
  queries (`@container`), rather than a fixed column count that only changes at global viewport
  breakpoints. Flag grids that would break or waste space inside sidebars, modals or split panes.
- **Translatable strings** — new or changed user-facing strings (`$t('...')` / `i18n.t('...')`,
  locale keys) should:
  - be complete and meaningful, avoiding single standalone words (e.g. `t('Name')`), since
    translators lack the surrounding context to disambiguate them;
  - use sentence case for English source strings (only the first word and proper nouns
    capitalised), not Title Case;
  - not duplicate an existing string. Before accepting a _new_ string, grep for the literal text in
    other `$t(...)` / `i18n.t(...)` calls or the base locale file. If a near-identical string
    exists, flag the new one as a duplicate and suggest reusing it — every distinct string adds
    translator workload across all supported languages.
- **Danger styling and confirmations** — `danger` and `remove` (which counts as danger) mark the
  click that cannot be undone, so they stay only on controls that act immediately. Flag a `danger`
  or `remove` trigger whose handler ends in `waitForConfirmation` / `waitForVariantConfirmation`,
  or opens a flyout that asks first. What replaces it depends on the kind of trigger: a `danger`
  button becomes `tertiary` with an icon naming the action (`trash3` for delete and discard,
  `arrow-counterclockwise` for reset); a menu item carries no variant at all, icon included; a
  `remove` icon button loses the variant, keeps its icon, and takes the variant UX decides per
  place (`tertiary` so far), so do not assume one. Flag a confirmation for irrecoverable loss
  (deleting records, resetting user settings, discarding unsaved changes, clearing filters or
  recent lists) whose confirm button is not `danger`: the `delete` and `unsaved` variants of
  `CommonConfirmationDialog` already render one, so only the default `confirm` variant needs
  `buttonVariant: 'danger'`. A control that asks only in some states (a dirty taskbar tab) follows
  the state.
  - Never flag a change to `i18n/*.po` as the fix. Those files are managed externally.

### Backend — `[backend]`

The conventions live in the sibling files routed in Step 1 — read those rather than reviewing Rails
practice from memory. Beyond them, the recurring concerns worth checking:

- **Query shape** — new associations rendered in a loop without `includes`/`preload` (N+1), a column
  introduced for lookup or filtering without an index, queries inside view or serializer code.
- **Work that grows with shared data** — a request path that newly reaches `find_each`, `.all.each`,
  `.all.detect` or a per-row decode over a table the caller does not own. Ask who can call it (the
  lowest permission that reaches it), how often, and what bounds it. A comment that accepts the cost
  because the operation is "rare" is an assumption about honest use: check whether the caller
  controls the frequency, and whether the change gives an existing expensive method a new caller.
- **Authorization** — new controller actions, GraphQL fields or mutations that reach data without
  going through a Pundit policy. This is `[security] P0`, not `[backend]`, when data is exposed.
- **Background jobs** — jobs that are not idempotent, that carry state across a retry, or that
  assume the record still exists when they run.

### Tests — `[test]`

New public behaviour should have tests: new public methods, new components, new endpoints, new
GraphQL fields. A bug fix should have a regression test that fails without the fix.

For every bug fix, ask: **would this regression test have caught the original bug?** Answer it by
reading the test's assertions against what the fix changes — a fix to the order of search results
whose test only checks which records are present passes before and after the fix, and proves
nothing. A test whose assertions do not reach the changed behaviour is a `[test]` finding, with the
same severity as a missing one. When reading cannot settle it, the finding asks the author for the
evidence: a failure at that assertion before the fix, and a pass after it.

`testing.md` covers how tests are written and run here. Flag the gap; do not write
the test as part of a review.

### Leftover artifacts and cleanup — `[cleanup]`

- Debug code, `console.log`, `binding.pry`, commented-out blocks, TODOs introduced by this change.
- Dead code the change orphaned — a method that is now unused, an import that is now unreferenced.
- Obvious duplication introduced by the change, and unnecessary complexity.

This matters most when reviewing an agent's own output, where scaffolding tends to survive into the
diff.
