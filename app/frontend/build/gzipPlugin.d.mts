// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/** A Vite plugin that writes a gzip version next to every emitted script and stylesheet. */
declare const gzipPlugin: () => {
  name: string
  apply: 'build'
  writeBundle: (outputOptions: { dir?: string }, bundle: Record<string, unknown>) => Promise<void>
}

export default gzipPlugin
