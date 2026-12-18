// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

/**
 * Finds the fields that select an object of a type with `id` without selecting
 * that `id` (no filesystem access — see plugin.js for the codegen hook that
 * calls this). The Apollo cache keys such an object by `__typename` and `id`;
 * without the `id` it is written inline, over the reference another query
 * keeps in the same field.
 *
 * @typedef {import('graphql').DocumentNode} DocumentNode
 * @typedef {import('graphql').GraphQLSchema} GraphQLSchema
 * @typedef {{ location?: string, document?: DocumentNode }} DocumentFile
 * @typedef {{ location?: string, line?: number }} Position
 * @typedef {Position & { fieldName: string, typeName: string, fieldLocation?: string, fieldLine?: number }} Finding
 */

const {
  Kind,
  TypeInfo,
  getNamedType,
  isAbstractType,
  isCompositeType,
  isObjectType,
  visit,
  visitWithTypeInfo,
} = require('graphql')

/**
 * @param {{ schema: GraphQLSchema, documents: DocumentFile[], allowedTypeNames: string[] }} args
 * @returns {Finding[]}
 */
const findMissingIdSelections = ({ schema, documents, allowedTypeNames }) => {
  const allowed = new Set(allowedTypeNames)

  const fragments = new Map()
  for (const { document } of documents) {
    for (const definition of document?.definitions ?? []) {
      if (definition.kind === Kind.FRAGMENT_DEFINITION) {
        fragments.set(definition.name.value, definition)
      }
    }
  }

  const requiresId = (type) => Boolean(type.getFields().id) && !allowed.has(type.name)

  // An inline fragment and the definition a spread names share the shape that
  // matters here: an optional type condition and a selection set.
  const branchOf = (selection) =>
    selection.kind === Kind.FRAGMENT_SPREAD ? fragments.get(selection.name.value) : selection

  const conditionOf = (branch) =>
    branch.typeCondition ? schema.getType(branch.typeCondition.name.value) : undefined

  const covers = (condition, type) =>
    condition === type || (isAbstractType(condition) && schema.isSubType(condition, type))

  // Only the response key `id` makes up the cache key, so an alias does not count.
  const isIdField = (selection) =>
    selection.name.value === 'id' && (!selection.alias || selection.alias.value === 'id')

  // An `id` that a variable can drop leaves the object without its cache key.
  const isConditional = (selection) =>
    selection.directives?.some(({ name }) => name.value === 'include' || name.value === 'skip') ??
    false

  const selectsId = (selectionSet, type, seen = new Set()) =>
    selectionSet.selections.some((selection) => {
      if (isConditional(selection)) return false
      if (selection.kind === Kind.FIELD) return isIdField(selection)

      const branch = branchOf(selection)
      if (!branch || seen.has(branch)) return false
      seen.add(branch)

      const condition = conditionOf(branch)

      return (!condition || covers(condition, type)) && selectsId(branch.selectionSet, type, seen)
    })

  const isDataField = (selection) =>
    selection.kind === Kind.FIELD && selection.name.value !== '__typename'

  // The object types the selection of a field has data for, each with the node
  // that brings it in: the field itself, an inline fragment or the definition
  // a spread names. A selection on an interface counts for every type that can
  // reach it, as soon as it selects a field of its own.
  const selectedObjectTypes = (fieldNode, fieldType) => {
    const origins = new Map()
    // Per branch, as a branch reached first through a narrower condition still
    // has to be followed for the types a wider spread of it lets through.
    const typesReachingBranch = new Map()

    const add = (type, origin) => {
      if (!origins.has(type)) origins.set(type, origin)
    }

    // `reachingTypes` are the object types the conditions passed so far let through.
    const collect = (origin, condition, reachingTypes) => {
      if (isObjectType(condition) || origin.selectionSet.selections.some(isDataField)) {
        reachingTypes.forEach((type) => add(type, origin))
      }

      if (isObjectType(condition)) return

      for (const selection of origin.selectionSet.selections) {
        if (selection.kind === Kind.FIELD) continue

        const branch = branchOf(selection)
        if (!branch) continue

        const branchCondition = conditionOf(branch) ?? condition
        const reached = typesReachingBranch.get(branch) ?? new Set()
        typesReachingBranch.set(branch, reached)

        const newTypes = reachingTypes.filter(
          (type) => covers(branchCondition, type) && !reached.has(type),
        )
        if (newTypes.length === 0) continue
        newTypes.forEach((type) => reached.add(type))

        collect(branch, branchCondition, newTypes)
      }
    }

    collect(
      fieldNode,
      fieldType,
      isObjectType(fieldType) ? [fieldType] : schema.getPossibleTypes(fieldType),
    )

    return origins
  }

  const positionOf = (node, documentLocation) => ({
    location: node.loc?.source.name ?? documentLocation,
    line: node.loc?.startToken.line,
  })

  const findings = []

  for (const { location, document } of documents) {
    if (!document) continue

    const typeInfo = new TypeInfo(schema)

    visit(
      document,
      visitWithTypeInfo(typeInfo, {
        Field(node) {
          if (!node.selectionSet) return

          const type = getNamedType(typeInfo.getType())
          if (!isCompositeType(type)) return

          for (const [objectType, origin] of selectedObjectTypes(node, type)) {
            if (!requiresId(objectType) || selectsId(node.selectionSet, objectType)) continue

            // The branch rather than the field, as a branch an extension file
            // merged in is fixed in that file.
            const field = positionOf(node, location)
            const branch = origin.loc ? positionOf(origin) : field
            const isInOtherDocument = branch.location !== field.location

            findings.push({
              ...branch,
              fieldName: node.name.value,
              typeName: objectType.name,
              ...(isInOtherDocument && { fieldLocation: field.location, fieldLine: field.line }),
            })
          }
        },
      }),
    )
  }

  return findings
}

module.exports = { findMissingIdSelections }
