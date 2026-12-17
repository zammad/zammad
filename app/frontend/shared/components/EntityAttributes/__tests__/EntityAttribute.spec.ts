// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { keyBy } from 'lodash-es'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'

import { i18n } from '#shared/i18n.ts'

import EntityAttributeContent from '../EntityAttribute.vue'

import attributes from './attributes.json'

vi.hoisted(() => {
  vi.setSystemTime('2021-04-09T10:11:12Z')
})

const attributesByKey = keyBy(attributes, 'name')

const object = {
  login: 'some_object',
  address: 'Berlin\nStreet\nHouse',
  vip: true,
  note: 'note',
  active: true,
  objectAttributeValues: [
    {
      attribute: attributesByKey.date_attribute,
      value: '2022-08-19',
      __typename: 'ObjectAttributeValue',
    },
    {
      attribute: attributesByKey.textarea_field,
      value: 'textarea text',
    },
    {
      attribute: {
        ...attributesByKey.integer_field,
        dataOption: {
          ...attributesByKey.integer_field.dataOption,
          linktemplate: 'https://integer.com/#{render}',
        },
      },
      value: 600,
      renderedLink: 'https://integer.com/rendered',
    },
    {
      attribute: attributesByKey.date_time_field,
      value: '2022-08-11T05:00:00.000Z',
    },
    {
      attribute: attributesByKey.single_select,
      value: 'key1',
    },
    {
      attribute: attributesByKey.multi_select_field,
      value: ['key1', 'key2'],
    },
    {
      attribute: attributesByKey.single_tree_select,
      value: 'key1::key1_child1',
    },
    {
      attribute: attributesByKey.multi_tree_select,
      value: ['key1', 'key2', 'key2::key2_child1'],
    },
    {
      attribute: attributesByKey.some_url,
      value: 'https://url.com',
    },
    {
      attribute: attributesByKey.some_email,
      value: 'email@email.com',
    },
    {
      attribute: attributesByKey.phone,
      value: '+49 123456789',
    },
    {
      attribute: attributesByKey.external_attribute,
      value: { value: 1, label: 'Display External' },
    },
  ],
}

describe('common entity attribute interface', () => {
  beforeEach(() => {
    mockApplicationConfig({
      pretty_date_format: 'absolute',
    })
  })

  test('renders all available attributes', () => {
    i18n.setTranslationMap(
      new Map([
        ['FORMAT_DATE', 'dd/mm/yyyy'],
        ['FORMAT_DATETIME', 'dd/mm/yyyy HH:MM'],
      ]),
    )

    const view = renderComponent(EntityAttributeContent, {
      props: {
        object,
        attribute: attributesByKey.login,
      },
      router: true,
      store: true,
    })

    expect(view.getByText(object.login)).toBeInTheDocument()
  })

  test('show dash for empty fields', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        object: {
          login: '',
        },
        attribute: attributesByKey.login,
      },
    })

    expect(view.getByText('-')).toBeInTheDocument()
  })

  it('translates translatable', () => {
    const translatable = (attr: any) => ({
      ...attr,
      dataOption: {
        ...attr.dataOption,
        translate: true,
      },
    })

    i18n.setTranslationMap(new Map([['Display1', 'llave1']]))

    const view = renderComponent(EntityAttributeContent, {
      props: {
        object,
        attribute: translatable(attributesByKey.single_select),
      },
      router: true,
    })

    expect(view.getByText('llave1')).toBeInTheDocument()
  })

  describe('multi value attributes', () => {
    const renderValue = (attribute: any, value: string[]) =>
      renderComponent(EntityAttributeContent, {
        props: {
          object: { objectAttributeValues: [{ attribute, value }] },
          attribute,
        },
        router: true,
      })

    const multiSelect = (dataOption: Record<string, unknown> = {}) => ({
      ...attributesByKey.multi_select_field,
      dataOption: {
        ...attributesByKey.multi_select_field.dataOption,
        historical_options: { key1: 'Zebra', key2: 'Apple', key3: 'Mango' },
        ...dataOption,
      },
    })

    it('shows multiselect values sorted by display name, not in saved order', () => {
      const view = renderValue(multiSelect(), ['key1', 'key3', 'key2'])

      expect(view.getByText('Apple, Mango, Zebra')).toBeInTheDocument()
    })

    it('shows multiselect values sorted by their translation', () => {
      i18n.setTranslationMap(
        new Map([
          ['Zebra', 'Affe'],
          ['Apple', 'Zitrone'],
        ]),
      )

      const view = renderValue(multiSelect({ translate: true }), ['key2', 'key3', 'key1'])

      expect(view.getByText('Affe, Mango, Zitrone')).toBeInTheDocument()
    })

    it('shows multiselect values in option order when custom sort is enabled', () => {
      const view = renderValue(
        multiSelect({
          customsort: 'on',
          options: [
            { name: 'Mango', value: 'key3' },
            { name: 'Zebra', value: 'key1' },
            { name: 'Apple', value: 'key2' },
          ],
        }),
        ['key2', 'key1', 'key3'],
      )

      expect(view.getByText('Mango, Zebra, Apple')).toBeInTheDocument()
    })

    it('shows a multiselect value without a known option last', () => {
      const view = renderValue(multiSelect(), ['aaa_unknown', 'key1', 'key2'])

      expect(view.getByText('Apple, Zebra, aaa_unknown')).toBeInTheDocument()
    })

    it('shows a value named like an inherited object property as unknown value', () => {
      const view = renderValue(multiSelect(), ['toString', 'key1', 'constructor'])

      expect(view.getByText('Zebra, constructor, toString')).toBeInTheDocument()
    })

    it('shows values that were removed from the custom sorted options last, sorted by name', () => {
      const view = renderValue(
        multiSelect({
          customsort: 'on',
          historical_options: { key1: 'Zebra', key2: 'Apple', key3: 'Mango', key4: 'Kiwi' },
          options: [
            { name: 'Mango', value: 'key3' },
            { name: 'Zebra', value: 'key1' },
          ],
        }),
        ['key4', 'key1', 'key2', 'key3'],
      )

      expect(view.getByText('Mango, Zebra, Apple, Kiwi')).toBeInTheDocument()
    })

    it('shows multi tree select values sorted by their translated path', () => {
      i18n.setTranslationMap(
        new Map([
          ['key1', 'zulu'],
          ['key2', 'alpha'],
        ]),
      )

      const view = renderValue(
        {
          ...attributesByKey.multi_tree_select,
          dataOption: { ...attributesByKey.multi_tree_select.dataOption, translate: true },
        },
        ['key1', 'key2::key2_child1', 'key2'],
      )

      expect(view.getByText('alpha, alpha › key2_child1, zulu')).toBeInTheDocument()
    })

    it('shows multi tree select values sorted by their path', () => {
      const view = renderValue(attributesByKey.multi_tree_select, [
        'key2::key2_child1',
        'key2',
        'key1',
      ])

      expect(view.getByText('key1, key2, key2 › key2_child1')).toBeInTheDocument()
    })
  })

  it('renders links', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        object,
        attribute: attributesByKey.integer_field,
      },
      router: true,
    })

    const link = view.getByRole('link', { name: '600' })

    expect(link).toHaveAttribute('href', 'https://integer.com/rendered')
    expect(link).toHaveAttribute('target', '_blank')
  })

  it('renders user relation', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        object: {
          customer: {
            fullname: 'John Doe',
          },
        },
        attribute: {
          name: 'customer_id',
          dataType: 'user_autocompletion',
          dataOption: {
            relation: 'User',
            belongs_to: 'customer',
          },
        },
      },
      router: true,
    })

    expect(view.getByText('John Doe')).toBeInTheDocument()
  })

  it('renders user secondary organizations', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        object: {
          secondaryOrganizations: {
            edges: [
              {
                node: {
                  name: 'Example',
                },
              },
              {
                node: {
                  name: 'Test',
                },
              },
            ],
            totalCount: 1,
          },
        },
        attribute: {
          name: 'organization_ids',
          dataType: 'autocompletion_ajax',
          dataOption: {
            relation: 'Organization',
            belongs_to: 'secondaryOrganizations',
          },
        },
      },
      router: true,
    })

    expect(view.getByText('Example, Test')).toBeInTheDocument()
  })

  it('renders textarea in table mode', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        attribute: attributesByKey.address,
        object,
        mode: 'table',
      },
      router: true,
    })

    expect(view.getByText('Berlin Street House')).toBeInTheDocument()
  })

  it('renders textarea in view mode', () => {
    const view = renderComponent(EntityAttributeContent, {
      props: {
        attribute: attributesByKey.address,
        object,
      },
      router: true,
    })

    expect(view.getByText('Berlin')).toHaveTextContent(/^Berlin$/)
    expect(view.getByText('Street')).toHaveTextContent(/^Street$/)
    expect(view.getByText('House')).toHaveTextContent(/^House$/)
  })
})
