# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  module ObjectManager
    class FrontendAttributes < BaseQueryWithPayload

      description 'Fetch meta information about object manager attributes for usage in frontend.'

      argument :object, Gql::Types::Enum::ObjectManagerObjectsType, description: 'Object name to fetch meta information for'

      field :attributes, [Gql::Types::ObjectManager::FrontendAttributeType, { null: false }], null: false, description: 'Attributes to be shown in the frontend'
      field :screens, [Gql::Types::ObjectManager::ScreenAttributesType, { null: false }], null: false, description: 'Screens with attributes to be shown in the frontend'

      def resolve(object:)
        result = object_manager_attributes(object)

        if object == 'Ticket' && context.current_user.permissions?('ticket.customer+ticket.agent')
          agent_customer_attrs = object_manager_attributes(object, act_as_customer: true)

          customer_edit_screen = agent_customer_attrs[:screens].find { it[:name] == 'edit' }
          # edit_customer screen is used by Agent-Customers in tickets they have customer access to.
          # Regular customers still use the edit screen.
          customer_edit_screen[:name] = 'edit_customer'

          result[:screens] << customer_edit_screen
        end

        result
      end

      private

      def object_manager_attributes(object, act_as_customer: false)
        object_attributes = ::ObjectManager::Object
          .new(object)
          .attributes(context.current_user, nil, data_only: false, act_as_customer:)

        frontend_attributes = []
        frontend_screens = {}

        object_attributes.each do |element|
          prepare_attribute_frontend_screens(frontend_screens, element.screens, element.attribute.name)

          frontend_attributes << frontend_attribute_fields(element)
        end

        {
          attributes: frontend_attributes,
          screens:    frontend_screens.sort.map { |screen, attributes| { name: screen, attributes: attributes } }
        }
      end

      def frontend_attribute_fields(element)
        attribute = element.attribute

        {
          name:        attribute[:name],
          display:     attribute[:display],
          data_type:   attribute[:data_type],
          data_option: frontend_data_option(attribute),
          screens:     element.screens,
          is_internal: attribute[:internal],
        }
      end

      # A new hash: the attribute records are shared within the request.
      def frontend_data_option(attribute)
        data_option = attribute.public_data_option
        return data_option if data_option[:relation].blank? || data_option[:belongs_to].present?

        data_option.merge(belongs_to: attribute[:name].humanize(capitalize: false))
      end

      def prepare_attribute_frontend_screens(frontend_screens, screens, name)
        screens.each do |screen, screen_data|
          frontend_screens[screen] ||= []

          next if !apply_screen_filter?(screen, screen_data)

          frontend_screens[screen] << name
        end
      end

      def apply_screen_filter?(screen, screen_data)
        return false if screen_data.empty?

        shown = screen_data['shown']
        return true if shown.nil? || shown == true || core_workflow_screen?(screen)

        false
      end

      def core_workflow_screen?(screen)
        core_workflow? && object_class.core_workflow_screens.include?(screen)
      end

      def core_workflow?
        @core_workflow ||= object_class.include?(ChecksCoreWorkflow)
      end

      def object_class
        @object_class = "::#{context[:current_arguments][:object]}".constantize
      end
    end
  end
end
