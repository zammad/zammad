# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# frozen_string_literal: true

module Gql::Types
  class TextModuleType < Gql::Types::BaseObject
    include Gql::Types::Concerns::IsModelObject
    include Gql::Types::Concerns::HasInternalNoteField
    include Gql::Types::Concerns::HasPunditAuthorization

    description 'Text modules'

    field :name, String, null: false

    field :group_names, [String], description: 'Names of the groups the text module is limited to, for text module admins only'

    field :keywords, String
    field :active, Boolean, null: false
    field :content, String

    field :rendered_content, String do
      argument :template_render_context, Gql::Types::Input::TemplateRenderContextInputType, description: 'Context data for the text module rendering, e.g. customer data.'
    end

    field :groups, Gql::Types::GroupType.connection_type

    internal_fields do
      field :group_ids, [Integer], description: 'Internal IDs of the groups the text module is limited to'
    end

    # Text module admins need the names in their list, also of groups they have no access to themselves.
    def group_names
      return if !context.current_user.permissions?('admin.text_module')

      @object.groups.map(&:name)
    end

    def rendered_content(template_render_context:)
      NotificationFactory::Renderer.new(
        objects:  template_render_context.to_context_hash,
        template: @object.content,
        escape:   false
      ).render(debug_errors: false)

    end
  end
end
