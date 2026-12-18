# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  module ObjectAttributeValuesInterface
    include Gql::Types::BaseInterface

    description 'Custom object fields (only non-internal & active)'

    scoped_fields do
      field :object_attribute_values, [Gql::Types::ObjectAttributeValueType, { null: false }]
    end

    def object_attribute_values
      return [] if !@object || !context.current_user?

      find_object_attributes.reduce([]) do |result, oa|
        result << { attribute: attribute_hash(oa.attribute), value: @object[oa.attribute[:name].to_sym], parent: @object }
      end
    end

    def find_object_attributes
      non_internal_object_attributes.visible_elements(context.current_user, @object)
    end

    private

    # A namespace is not carried into the context of later subscription updates, unlike context[] values.
    def non_internal_object_attributes
      context.namespace(:object_attribute_values)[@object.class.name] ||= ::ObjectManager::Object.new(@object.class.name, skip_internal: true)
    end

    def attribute_hash(attribute)
      {
        name:        attribute[:name],
        display:     attribute[:display],
        data_type:   attribute[:data_type],
        data_option: attribute.public_data_option,
      }
    end
  end
end
