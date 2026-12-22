// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createHash } from 'node:crypto'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

import { defineConfig } from 'vite'

import gzipPlugin from './app/frontend/build/gzipPlugin.mjs'

const dir = dirname(fileURLToPath(import.meta.url))
const sourceDir = resolve(dir, 'public/assets/chat')

const locales = readdirSync(resolve(sourceDir, 'locales'))
  .filter((file) => file.endsWith('.js'))
  .map((file) => file.replace(/\.js$/, ''))
  .sort()

// The stylesheet and the catalogs are shared with the old widget and committed under fixed names.
const files = [
  { name: 'chat', extension: 'css', source: 'chat.css' },
  ...locales.map((locale) => ({
    name: `locales/${locale}`,
    extension: 'js',
    source: `locales/${locale}.js`,
  })),
].map((file) => ({ ...file, content: readFileSync(resolve(sourceDir, file.source)) }))

// One digest for all of them: the script cannot ask for their names, it has them compiled in.
const digest = files
  .reduce((hash, { name, content }) => hash.update(name).update(content), createHash('sha256'))
  .digest('hex')
  .slice(0, 8)

// The chat widget for websites: one classic script, which the main build with its modules cannot
// produce. Web servers keep files below /assets/ for good, so every file carries a digest of its
// content in its name. The manifest tells Zammad which script the address in the snippets stands
// for.
export default defineConfig({
  publicDir: false,
  define: {
    ZAMMAD_CHAT_LOCALES: JSON.stringify(locales),
    ZAMMAD_CHAT_DIGEST: JSON.stringify(digest),
  },
  plugins: [
    {
      name: 'zammad-chat-widget-files',
      generateBundle() {
        files.forEach(({ name, extension, content }) => {
          this.emitFile({
            type: 'asset',
            fileName: `${name}-${digest}.${extension}`,
            source: content,
          })
        })
      },
    },
    gzipPlugin(),
  ],
  build: {
    outDir: resolve(sourceDir, 'widget'),
    emptyOutDir: true,
    copyPublicDir: false,
    manifest: 'manifest.json',
    rolldownOptions: {
      input: resolve(dir, 'app/frontend/apps/chat-widget/main.ts'),
      output: {
        format: 'iife',
        entryFileNames: 'widget-[hash].js',
      },
    },
  },
})
