// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { existsSync } from 'node:fs'
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { gunzipSync } from 'node:zlib'

import { afterEach, beforeEach, describe, expect, it } from 'vitest'

import gzipPlugin from '../gzipPlugin.mjs'

const files: Record<string, string> = {
  'assets/main-abc123.js': `console.log(${JSON.stringify('zammad '.repeat(500))})`,
  'assets/main-abc123.css': 'body { color: red; }\n'.repeat(100),
  'assets/tiny-abc123.js': '1',
  'assets/logo-abc123.svg': '<svg xmlns="http://www.w3.org/2000/svg"/>',
  '.vite/manifest.json': '{}',
}

describe('gzip plugin', () => {
  let dir: string

  beforeEach(async () => {
    dir = await mkdtemp(join(tmpdir(), 'zammad-gzip-plugin-'))

    await Promise.all(
      Object.entries(files).map(async ([fileName, content]) => {
        await mkdir(dirname(join(dir, fileName)), { recursive: true })
        await writeFile(join(dir, fileName), content)
      }),
    )

    const bundle = Object.fromEntries(Object.keys(files).map((fileName) => [fileName, {}]))

    await gzipPlugin().writeBundle({ dir }, bundle)
  })

  afterEach(async () => {
    await rm(dir, { recursive: true, force: true })
  })

  it.each(['assets/main-abc123.js', 'assets/main-abc123.css', 'assets/tiny-abc123.js'])(
    'writes a gzip version of %s that decompresses to the original',
    async (fileName) => {
      const compressed = await readFile(join(dir, `${fileName}.gz`))

      expect(gunzipSync(compressed).toString()).toBe(files[fileName])
    },
  )

  it.each(['assets/logo-abc123.svg', '.vite/manifest.json'])(
    'leaves %s uncompressed',
    (fileName) => {
      expect(existsSync(join(dir, `${fileName}.gz`))).toBe(false)
    },
  )

  it('applies to builds only', () => {
    expect(gzipPlugin().apply).toBe('build')
  })
})
