# Chat

## Recreating the Static Zammad Chat Build

From the repository root you can run:

```sh
(cd public/assets/images && pnpm install --frozen-lockfile && pnpm exec gulp build)

[11:13:03] Using gulpfile zammad/public/assets/chat/gulpfile.js
[11:13:03] Starting 'build'...
[11:13:03] Starting 'js'...
[11:13:03] Starting 'no_jquery'...
[11:13:03] Starting 'css'...
[11:13:03] Finished 'js' after 6.21 ms
[11:13:03] Finished 'no_jquery' after 7.75 ms
[11:13:03] Finished 'css' after 8.81 ms
[11:13:03] Finished 'build' after 9.8 ms
```

## Development Mode

This is useful when developing. Gulp will watch the files for changes and start rebuilds automatically.

```sh
pnpm exec gulp
[11:14:46] Using gulpfile ~/wz/zammad/public/assets/chat/gulpfile.js
[11:14:46] Starting 'default'...
```

## Widget of the New Stack

The widget that talks to the GraphQL API is built from `app/frontend/apps/chat-widget/` into
`widget/` in this directory: its script, and copies of `chat.css` and of the translations in
`locales/`. Each file has a digest of its content in its name, because web servers keep files below
`/assets/` for good. Websites load the script from `/chat/widget.js`, which redirects to the script of
the current build. The directory is not committed, `rake assets:precompile` builds it. To build it by
hand, run from the repository root:

```sh
pnpm build:chat-widget
```

`znuny-widget.html` shows it on a test page. The query parameters `chatId`, `show`, `idleTimeout`,
`inactiveTimeout` and `waitingListTimeout` (in minutes) override the options it is created with.

Its translations in `locales/` are written by `rails generate zammad:translation_catalog --full`. The
build copies them and the stylesheet, so build the widget again after one of them changed or a
language was added.
