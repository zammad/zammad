// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/**
 * graphql-codegen plugin that fails the generation when a document selects an
 * object of a type with `id` without that `id`. It generates nothing: codegen
 * takes no custom validation rules, and the `validate` hook of a plugin is the
 * one place that sees the documents after the document transforms ran.
 *
 * Belongs on an output that receives every document in one call, as a
 * fragment of another document is only followed when it is part of that call.
 */

const path = require('path')

const { allowedTypeNames } = require('./allowList.js')
const { findMissingIdSelections } = require('./findMissingIdSelections.js')

const allowListPath = path.relative(process.cwd(), require.resolve('./allowList.js'))

const describePosition = (location, line) => {
  const documentPath = location ? path.relative(process.cwd(), location) : 'unknown document'

  return line ? `${documentPath}:${line}` : documentPath
}

// A branch in another document than its field names both: several fields can
// use the same fragment, and each of them is a finding.
const describeFinding = ({ location, line, fieldName, typeName, fieldLocation, fieldLine }) => {
  const field = fieldLocation
    ? `field '${fieldName}' (${describePosition(fieldLocation, fieldLine)})`
    : `field '${fieldName}'`

  return `  ${describePosition(location, line)}: ${field} selects '${typeName}' without 'id'.`
}

const validate = async (schema, documents) => {
  const findings = findMissingIdSelections({ schema, documents, allowedTypeNames })
  if (findings.length === 0) return

  throw new Error(
    [
      `[graphql-required-id-selection] ${findings.length} selection(s) of a type with 'id' do not select it:`,
      ...findings.map(describeFinding),
      `Select 'id' there, or put the type on the allow list in ${allowListPath}.`,
    ].join('\n'),
  )
}

const plugin = () => ''

module.exports = { plugin, validate }
