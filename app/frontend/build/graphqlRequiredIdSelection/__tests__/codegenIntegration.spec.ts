// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/**
 * Proves that the real codegen pipeline calls the `validate` hook of the
 * plugin, that a finding fails the run, and that the hook gets the documents
 * after the extension transform merged the add-on files into them.
 */

import { readFileSync } from 'fs'
import { resolve } from 'path'

import { executeCodegen } from '@graphql-codegen/cli'
import { describe, expect, it } from 'vitest'

// eslint-disable-next-line @typescript-eslint/no-require-imports
const graphqlDocumentExtensions = require('../../graphqlDocumentExtensions/transform.js')
const { graphqlDocumentExtensionsTransform } = graphqlDocumentExtensions

const fixturesDir = resolve(__dirname, 'fixtures')
const schemaSdl = readFileSync(resolve(fixturesDir, 'testSchema.graphql'), 'utf8')

// Mirrors the `types.ts` output of the repository config: one output for all
// documents, with the plugin given relative to the working directory.
const generate = (fixture: string) => {
  const baseDocumentPath = resolve(fixturesDir, fixture, 'base.graphql')

  return executeCodegen({
    schema: schemaSdl,
    documents: [baseDocumentPath],
    generates: {
      [resolve(fixturesDir, fixture, 'types.ts')]: {
        documents: [baseDocumentPath],
        plugins: [
          'typescript-operations',
          './app/frontend/build/graphqlRequiredIdSelection/plugin.js',
        ],
        documentTransforms: [graphqlDocumentExtensionsTransform],
      },
    },
  })
}

describe('required id selection in the codegen pipeline', () => {
  it('generates when the base document and its extension select the id', async () => {
    const { result, error } = await generate('idSelected')

    expect(error).toBeNull()
    expect(result).toHaveLength(1)
    expect(result[0].content).toContain('addonProjects')
  })

  it('fails the run for a field that only an extension document added', async () => {
    const { error } = await generate('extensionWithoutId')

    expect(error?.message).toContain(
      "app/frontend/build/graphqlRequiredIdSelection/__tests__/fixtures/extensionWithoutId/base.extensions/addon.graphql:4: field 'addonProjects' selects 'AddonProject' without 'id'.",
    )
    expect(error?.message).toContain('app/frontend/build/graphqlRequiredIdSelection/allowList.js')
  })

  it('names the extension document for a union branch that an extension fragment added', async () => {
    const { error } = await generate('extensionFragmentWithoutId')

    expect(error?.message).toContain(
      "app/frontend/build/graphqlRequiredIdSelection/__tests__/fixtures/extensionFragmentWithoutId/base.extensions/addon.graphql:3: field 'search' (app/frontend/build/graphqlRequiredIdSelection/__tests__/fixtures/extensionFragmentWithoutId/base.graphql:4) selects 'AddonProject' without 'id'.",
    )
  })
})
