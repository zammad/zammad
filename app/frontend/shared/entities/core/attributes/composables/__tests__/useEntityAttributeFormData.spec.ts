// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createPinia, setActivePinia } from 'pinia'
import { effectScope } from 'vue'

import { mockGraphQLApi } from '#tests/support/mock-graphql-api.ts'
import { waitForTimeout } from '#tests/support/utils.ts'

import { EnumObjectManagerObjects } from '#shared/graphql/types.ts'

import { ObjectManagerFrontendAttributesDocument } from '../../graphql/queries/objectManagerFrontendAttributes.api.ts'
import { useEntityAttributeFormData } from '../useEntityAttributeFormData.ts'
import { useEntityAttributes } from '../useEntityAttributes.ts'

import objectFrontendAttributes from './mocks/objectFrontendAttributes.json'

import type { EntityAttribute } from '../../types/store.ts'

const mockOrganizationObjectManagerAttributes = () => {
  mockGraphQLApi(ObjectManagerFrontendAttributesDocument).willResolve({
    objectManagerFrontendAttributes: objectFrontendAttributes,
  })
}

const getEntityAttributeLookup = async () => {
  mockOrganizationObjectManagerAttributes()

  const { attributesLookup } = useEntityAttributes(EnumObjectManagerObjects.Organization)
  await waitForTimeout()

  return attributesLookup
}

const scope = effectScope()

describe('useEntityAttributeFormFields', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
  })

  it('check for correct internal values and additional object attribute values', async () => {
    await scope.run(async () => {
      const entityAttributesLookup = await getEntityAttributeLookup()

      const { internalObjectAttributeValues, additionalObjectAttributeValues } =
        useEntityAttributeFormData(EnumObjectManagerObjects.Ticket, entityAttributesLookup.value, {
          formId: '123456',
          name: 'Example',
          textarea: 'some example',
        })

      expect(internalObjectAttributeValues).toEqual({
        name: 'Example',
      })
      expect(additionalObjectAttributeValues).toEqual([
        {
          name: 'textarea',
          value: 'some example',
        },
      ])
    })
  })

  it('submits the ticket sharing selections as ids of their relation', async () => {
    await scope.run(async () => {
      const entityAttributesLookup = await getEntityAttributeLookup()

      const { internalObjectAttributeValues, additionalObjectAttributeValues } =
        useEntityAttributeFormData(
          EnumObjectManagerObjects.Organization,
          entityAttributesLookup.value,
          {
            formId: '123456',
            sharing_mode: 'per_role',
            sharing_role_ids: [3, 4],
            sharing_member_ids: ['gid://zammad/User/5'],
          },
        )

      expect(internalObjectAttributeValues).toEqual({
        sharingMode: 'per_role',
        sharingRoleIds: ['gid://zammad/Role/3', 'gid://zammad/Role/4'],
        sharingMemberIds: ['gid://zammad/User/5'],
      })
      expect(additionalObjectAttributeValues).toEqual([])
    })
  })

  it('submits emptied ticket sharing selections as empty lists', async () => {
    await scope.run(async () => {
      const entityAttributesLookup = await getEntityAttributeLookup()

      const { internalObjectAttributeValues } = useEntityAttributeFormData(
        EnumObjectManagerObjects.Organization,
        entityAttributesLookup.value,
        {
          formId: '123456',
          sharing_mode: 'per_role',
          sharing_role_ids: [],
          sharing_member_ids: [],
        },
      )

      expect(internalObjectAttributeValues).toEqual({
        sharingMode: 'per_role',
        sharingRoleIds: [],
        sharingMemberIds: [],
      })
    })
  })

  it('turns relation IDs into global IDs of the relation class', () => {
    const relationAttribute = (name: string, relation: string): EntityAttribute => ({
      name,
      display: name,
      dataType: 'select',
      dataOption: { relation },
      isInternal: true,
    })

    const lookup = new Map([
      ['email_address_id', relationAttribute('email_address_id', 'EmailAddress')],
      ['state_id', relationAttribute('state_id', 'TicketState')],
    ])

    const { internalObjectAttributeValues } = useEntityAttributeFormData(
      EnumObjectManagerObjects.Group,
      lookup,
      { email_address_id: 3, state_id: 2 },
    )

    expect(internalObjectAttributeValues).toEqual({
      emailAddressId: 'gid://zammad/EmailAddress/3',
      stateId: 'gid://zammad/Ticket::State/2',
    })
  })
})
