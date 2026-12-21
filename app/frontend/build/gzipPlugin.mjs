// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { readFile, writeFile } from 'node:fs/promises'
import { join } from 'node:path'
import { promisify } from 'node:util'
import { constants, gzip } from 'node:zlib'

const gzipAsync = promisify(gzip)

const COMPRESSIBLE = /\.(js|css)$/

/**
 * @param {string} path
 * @returns {Promise<void>}
 */
const writeGzip = async (path) => {
  const compressed = await gzipAsync(await readFile(path), {
    level: constants.Z_BEST_COMPRESSION,
  })

  await writeFile(`${path}.gz`, compressed)
}

// Writes a `.gz` next to every emitted script and stylesheet, as Sprockets does for the legacy
// bundles, so that web servers and `ActionDispatch::Static` serve them without compressing.
export default () => ({
  name: 'zammad-plugin-gzip',
  apply: 'build',
  /**
   * @param {{ dir?: string }} outputOptions
   * @param {Record<string, unknown>} bundle
   * @returns {Promise<void>}
   */
  async writeBundle(outputOptions, bundle) {
    if (!outputOptions.dir) return

    await Promise.all(
      Object.keys(bundle)
        .filter((fileName) => COMPRESSIBLE.test(fileName))
        .map((fileName) => writeGzip(join(outputOptions.dir, fileName))),
    )
  },
})
