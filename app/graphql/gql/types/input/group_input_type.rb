# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Input
  class GroupInputType < Gql::Types::BaseInputObject
    include Gql::Types::Input::Concerns::ProvidesObjectAttributeValues

    description 'The group add/update fields.'

    argument :name_last, String, required: false, description: 'The group name, without the names of the parent groups'
    argument :parent_id, GraphQL::Types::ID, required: false, description: 'The parent group'
    argument :assignment_timeout, Integer, required: false, description: 'Assignment timeout in minutes'
    argument :follow_up_possible, String, required: false, description: 'Whether follow-ups reopen closed tickets'
    argument :reopen_time_in_days, Integer, required: false, description: 'Days in which a follow-up may reopen a ticket'
    # A select attribute with the options 'true' and 'false', so the form sends either strings or booleans.
    argument :follow_up_assignment, GraphQL::Types::JSON, required: false, description: 'Assign follow-ups to the latest agent again',
      prepare: :cast_boolean
    argument :email_address_id, GraphQL::Types::ID, required: false, description: 'The sending email address'
    argument :signature_id, GraphQL::Types::ID, required: false, description: 'The signature'
    argument :shared_drafts, Boolean, required: false, description: 'Whether shared drafts are enabled'
    argument :summary_generation, Gql::Types::Enum::TicketSummaryGeneration, required: false, description: 'When the ticket summary is generated'
    argument :active, Boolean, required: false, description: 'The group active flag'
    argument :note, String, required: false, description: 'The group note'

    RELATIONS = { parent_id: ::Group, email_address_id: ::EmailAddress, signature_id: ::Signature }.freeze

    def self.object_attribute_values_object
      'Group'
    end

    transform :transform_relation_ids

    def self.cast_boolean(value, _ctx)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    # The object attribute form sends the relations as GIDs, the model takes their internal IDs.
    def transform_relation_ids(payload)
      payload.to_h.tap do |result|
        RELATIONS.each do |key, model|
          next if !result.key?(key)

          result[key] = relation_id(result[key], model)
        end
      end
    end

    private

    def relation_id(id, model)
      return if id.blank?

      Gql::ZammadSchema.internal_id_from_id(id, type: model) || raise(ActiveRecord::RecordNotFound, "Could not find #{model} #{id}")
    end
  end
end
