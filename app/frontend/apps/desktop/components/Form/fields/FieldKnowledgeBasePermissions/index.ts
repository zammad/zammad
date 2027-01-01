// Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

import createInput from '#shared/form/core/createInput.ts'
import formUpdaterTrigger from '#shared/form/features/formUpdaterTrigger.ts'

import FieldKnowledgeBasePermissionsInput from './FieldKnowledgeBasePermissionsInput.vue'

const fieldDefinition = createInput(FieldKnowledgeBasePermissionsInput, ['permissionRows'], {
  features: [formUpdaterTrigger()],
})

export default {
  fieldType: 'kbPermissions',
  definition: fieldDefinition,
}
