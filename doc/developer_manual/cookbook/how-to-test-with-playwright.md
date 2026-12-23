# How to Test with RSpec and Playwright

System specs of the desktop view and of the mobile app are written directly against
[Playwright](https://playwright.dev) through
[playwright-ruby-client](https://playwright-ruby-client.vercel.app), without Capybara.
RSpec stays: factories, `let`, contexts and checks against the database work as in
every other spec. Specs of the legacy (CoffeeScript) app keep using Capybara, see
[How to test with RSpec / Capybara](how-to-test-with-rspec-and-capybara.md).

## Running

```bash
TEST_BROWSER_HEADLESS=1 RAILS_ENV=test VITE_TEST_MODE=1 bundle exec rspec spec/system/apps/desktop/ticket/create_spec.rb
```

- `TEST_BROWSER=firefox` runs the spec in Playwright's Firefox instead of Chromium.
- Locally, a one-time `pnpm playwright:install` downloads Chromium
  (`pnpm exec playwright install firefox` for Firefox).
- The app is served on `TEST_APP_PORT` (default `3002`), next to the Capybara specs.
- A failed example leaves a screenshot in `tmp/screenshots/` and a trace in
  `tmp/playwright-traces/`. Open the trace with
  `pnpm exec playwright show-trace <file>`: every step with the page as it was.
  An example with `required_envs` leaves neither: it works with real credentials, which a
  trace keeps in its action log.

## Writing a spec

Mark the spec with `type: :playwright`:

```ruby
RSpec.describe 'Desktop > Ticket > Create', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  it 'creates a new ticket' do
    open_desktop('/ticket/create')
    wait_for_form_to_settle('ticket-create')

    fill_field('Title', 'Example Ticket Title')
    search_for_option('Customer', customer.email, option: customer.fullname)
    select_option('Priority', '3 high')

    page.get_by_role('button', name: 'Create', exact: true).click

    expect(notification('Ticket has been created successfully')).to be_visible
    expect(Ticket.last).to have_attributes(title: 'Example Ticket Title')
  end
end
```

### Set-up system and isolation

The examples run against a set-up system: the auto wizard (`contrib/auto_wizard_test.json`)
creates `admin@example.com` (password `test`), `agent1@example.com`, groups and the like.
It runs once per process, not in every example. The Capybara specs (`type: :system`) share
this setup with the native ones, so the rules below apply to them as well:

- The setup runs inside a database transaction that stays open. Each example runs in a
  savepoint inside it and is rolled back afterwards, so examples do not see each other's
  records. Nothing is committed: rows and schema changes are rolled back once the process
  ends. Sequences are not, so IDs keep counting up as in every other spec.
- Schema changes of an example (`db_strategy: :reset`) are rolled back with its savepoint as
  well, so such examples share the setup too; the strategy only resets the cached column
  information afterwards.
- A group with `set_up: false`, a group that is neither `type: :playwright` nor
  `type: :system`, and such an example end this transaction first and with it the setup. The
  next browser example sets the system up again (about a second), so keep `set_up: false`
  examples together in their own files.
- Every run of context hooks ends it as well: `before(:context)` and `after(:context)` of the
  group, of the configuration and of gems, so their records live outside of any transaction.
  The examples between them share a setup of their own. A helper whose context hooks are added
  to every group would end it in every file: include such helpers only where they are needed,
  as `spec/support/rubocop.rb` does for RuboCop's.
- Some examples run the setup in every example, as before: examples with
  `performs_jobs: true`, and browser groups inside a group of another kind or a
  `set_up: false` group. Job examples end the shared setup before the job helpers clear the
  jobs and their locks.
- Work of the app that finishes only after its example was rolled back, e.g. a request the page
  sent at the very end, can reach the next example at most, never the ones after it.
- A failed example ends the setup as well, as a precaution: the next example gets a new one.
- If the transaction ends outside of Rails, e.g. through a raw `COMMIT`, the setup may
  remain in the database. The next example of any kind, or the end of the run, then fails
  instead of carrying on.
- The `authenticated_as` user of a native example is logged in without a password. An example that signs this
  user in through the login form gives it one, e.g. `create(:agent, password: 'test')`.

Each example gets a fresh browser context. `page` is the Playwright page, like in
Playwright for JavaScript and Python, so the
[Playwright documentation](https://playwright.dev/docs/locators) applies directly.

`open_desktop(route)` and `open_mobile(route)` open a route of the app and wait until it
has loaded. `reload_page` reloads the page and waits the same way. An example with
`app: :mobile` runs in a phone-sized viewport.

`open_desktop_ticket(ticket)` opens a ticket of the desktop view and waits until its form
is ready for input.

`open_personal_settings(user, section)` opens a section of the personal settings through
the user menu. It navigates inside the app, so the app state survives.

### Several tabs

`open_tab` opens another tab of the same browser, it shares the login and the storage
with `page`. The helpers act on `page`, `on_tab` lets them act on the other tab:

```ruby
open_desktop("/tickets/#{ticket.id}")

other_tab = open_tab
on_tab(other_tab) { open_desktop("/tickets/#{ticket.id}") }

select_option('Priority', '3 high')

on_tab(other_tab) do
  expect(selected_options('Priority')).to have_text('3 high')
end
```

### Logging in

Examples start logged in as the `authenticated_as` user. With `authenticated_as: false`,
`sign_in(username:, password:, remember_me:)` fills the login form of the desktop view and
of the mobile app.

`sign_out(user)` signs the user out through the user menu of the desktop view and waits
for the login form. It also ends the login of the `authenticated_as` user, which would
sign the next request in again, so a later `sign_in` starts signed out.

`VirtualAuthenticator.register(page)` mocks a security key for the WebAuthn login. It works
in Chromium only, an example skips itself with `PlaywrightNative::Browser.chromium?`.

### Several users

`as_user` gives another user a browser of their own and signs them in through the login
form, so the user needs a password (`test` by default). Inside the block the helpers act
on that user's page and `open_tab` opens that user's tabs, the browser is closed afterwards:

```ruby
let(:other_agent) { create(:agent, password: 'test', groups: [group]) }

as_user(other_agent) do
  open_desktop("/tickets/#{ticket.id}")
  add_internal_note_button.click
end
```

The login of the `authenticated_as` user is switched off inside the block, as it would
sign in the other browser as well. A failure inside the block keeps a screenshot and a
trace of that browser, named after the user's login.

`in_own_browser(name:)` is the same browser without a sign-in, for somebody who is not a
user, e.g. the visitor of a website with the chat widget. Its screenshot and trace are named
after `name`. The old chat widget talks to the legacy websocket server, which a Playwright
example only gets with `websocket: true`:

```ruby
it 'chats with a visitor of the old widget', websocket: true do
  in_own_browser(name: 'visitor') do
    page.goto("/assets/chat/znuny-no-jquery.html?port=#{WS_PORT}")
  end
end
```

### Finding elements

Find elements like assistive technology does: by role and accessible name, form
fields by their label. Avoid CSS classes, ids and `data-test-id`.

```ruby
page.get_by_role('button', name: 'Create', exact: true)
main_content.get_by_role('link', name: '+49 30 609854180')
flyout('New user').get_by_label('First name')
```

If an element cannot be found this way, it often lacks an accessible name in the
app. Prefer fixing the app over a CSS selector.

Page areas (`spec/support/playwright/page_areas.rb`):

| Helper                     | Finds                                                     |
| -------------------------- | --------------------------------------------------------- |
| `main_content`             | the main area                                             |
| `content_header`           | the header on top of the content in use, e.g. of a ticket |
| `page_navigation`          | the left navigation                                       |
| `main_sidebar`             | the left sidebar with the quick search                    |
| `taskbar_tabs`             | the taskbar tabs, in their order                          |
| `taskbar_tab(title)`       | the taskbar tab with this title                           |
| `content_sidebar`          | the sidebar next to the content, e.g. of a ticket         |
| `related_tickets`          | the linked tickets in the content sidebar                 |
| `user_menu(user)`          | the button of the user menu, named after the user         |
| `notifications_button`     | the bell that opens the online notifications              |
| `flyout(title)`            | the flyout with this title                                |
| `notification(text)`       | the notification with this text                           |
| `table_rows(caption)`      | the body rows of the table with this caption              |
| `ticket_article(text)`     | the article of a ticket with this text, with its actions  |
| `add_internal_note_button` | the button of a ticket that adds an internal note         |
| `visible_text(text)`       | an element with this rendered text, for `filter(has:)`    |

A ticket and the knowledge base keep a second header for the scrolled state, which takes
over when the content scrolls, e.g. when a ticket opens at its newest article. In a ticket
the header not in use only turns `inert`, and role locators do not skip it; the knowledge
base also hides it from assistive technology. Look for header controls inside
`content_header`, which finds the header in use in both. A locator through it looks for the
header anew on every use. The swap closes an open popover of the header, so let it happen
before opening one.

### Forms

The form helpers (`spec/support/playwright/form_helpers.rb`, the selection list ones in
`selection_list_helpers.rb`) find a field by its label and take `within:` to look inside
a flyout or dialog:

```ruby
fill_field('First name', 'Erika', within: flyout('New user'))
select_option('Priority', '3 high')
search_for_option('Group', group.name)                  # autocompletes and tree selects
search_for_option('CC', email) { |menu| menu.get_by_role('button').click }
expect(selected_options('Priority')).to have_text('3 high')
add_to_selection_list('Roles', 'Customer', add: 'Add role')            # a selection list
add_to_selection_list('Members', /Nicole/, add: 'Add member', query: 'Nic')
remove_from_selection_list('Roles', 'Customer', remove: 'Remove role')
expect(selected_options('Roles')).to have_text(['Customer (12)'])       # its entries
type_in_editor('Text', 'Bold text', :enter)             # a symbol presses that key
mention_in_editor('Text', agent)                        # picks the user from the suggestions
expect(editor('Text')).to contain_text('Bold text')
pick_date('Expiration date', Date.tomorrow)             # through the date picker
type_date('Expiration date', Date.tomorrow)             # typed with keys only
expect(date_input('Expiration date')).to have_value(Date.tomorrow.strftime('%m/%d/%Y'))
pick_date_time('Pending till', time)                    # date and time through the picker
type_date_time('Pending till', time)                    # typed with keys only
expect(date_input('Pending till')).to have_value(time.strftime('%m/%d/%Y %I:%M %P'))
```

`pick_date` and `type_date` handle date fields, `pick_date_time` and `type_date_time`
date and time fields. The picker shows the time once the day is picked. The date helpers
know only the en-US locale (`MM/DD/YYYY`, a 12-hour clock, en-US picker labels) and fail
for a user with another locale.

`type_in_editor` waits until the editor is ready and clicks it only if it has no focus
yet, so a cursor placed before stays where it is.

The helpers only see visible fields: views kept alive in the background, like other
taskbar tabs, keep their hidden fields.

A field that triggers the form updater waits for the server's answer on its own, so
specs never count form updater calls. A form is `aria-busy` while a form updater request
is open and sets the test flag `<form>.formUpdater.applied` once it has applied the
answer. The helpers wait for that flag and for no busy form before and after a change,
as one answer can lead to the next request. A field teleported out of its form, like the
ticket attributes in the sidebar, waits for any form of the page. Use
`await_form_updater('ticket-create') { … }` only for an action outside a field, e.g.
applying a template.

### Checking

`Playwright::Test::Matchers` wait until the expectation holds:

```ruby
expect(main_content).to contain_text('Franz Bauer')         # part of the text
expect(page.get_by_role('heading', level: 1)).to have_text('New ticket')  # whole text
expect(table_rows('Caller log')).to have_count(2)
expect(page).to have_url(%r{/desktop/tickets/\d+$})
expect(main_content).to not_contain_text('Ringing…')
expect(taskbar_tab(ticket.title)).to be_visible
```

- `have_text` compares the whole text, `contain_text` a part of it.
  playwright-ruby-client up to 1.64 still matches a part with `have_text` as well
  ([#401](https://github.com/YusukeIwaki/playwright-ruby-client/issues/401)),
  so write the one that fits now.
- Negations are `not_…` matchers (`not_contain_text`, `not_have_value`).
- The text matchers compare the rendered text (`innerText`), as Capybara's `have_text`
  did: hidden text does not count. Stock Playwright compares `textContent`, which
  includes it; `useInnerText: false` switches back.
- Rendered means: text for screen readers only counts, `text-transform` is applied (a
  state badge reads `OPEN`), blocks are separated by line breaks. A string is compared
  with normalized white space; in a regular expression write `\s*` between blocks, `.`
  does not cross a line break.
- The checked element itself has to be rendered. Role locators skip hidden elements, a
  CSS locator needs `.filter(visible: true)`.
- `filter(hasText:)` also matches hidden text, and a visibility check on the filtered
  element says nothing about that text, nor does `get_by_text`: both match a phrase that
  includes a hidden part of a rendered element. Where the element can hold hidden text,
  write `filter(has: visible_text('Text'))`, which matches the rendered text.
  `hasText` is fine for an element whose own text is meant, e.g. a paragraph.
- Regular expressions use `^` and `$` for the start and the end; Ruby's `\A` and `\z`
  do not reach the browser.
- The matchers take over RSpec's `be_empty`, `be_visible` and others: compare plain
  Ruby arrays with `eq([])`.
- Option names are camelCase, as in JavaScript: `filter(hasText: 'Text')`.

### Waiting for the app

`spec/support/playwright/test_flags.rb` waits for the app's test flags:
`wait_for_query`, `wait_for_mutation`, `wait_for_subscription_start`,
`wait_for_form_to_settle`, `wait_for_test_flag`; `test_flag_set?` checks a flag without
waiting. `wait_for_subscription_start` waits for the start flag and then until the server
listens, since an update pushed before that is lost. A first answer with data, e.g. an unseen
count above zero, sets no start flag: check that answer in the page, then call
`wait_for_subscription_listener`. Pass both helpers `scope: user` for a per-user subscription
and `entity:` for a per-object one, so that a channel of another user or object cannot satisfy
the wait. For state outside the browser, e.g. the database, use
`wait_until { missed_call.reload.done }`.
