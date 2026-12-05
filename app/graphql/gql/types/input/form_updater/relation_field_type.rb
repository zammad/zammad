# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types::Input::FormUpdater
  class RelationFieldType < Gql::Types::BaseInputObject

    description 'Represents the relation field information.'

    argument :name, String, description: 'Field name of the relation field, which the form updater lists as it defines it'

    # Still sent by a form loaded before the update, until it is reloaded.
    argument :relation, String, required: false, description: 'Ignored, the form updater defines the relation of a field itself', deprecation_reason: 'The form updater defines the relation of a field itself.'
    argument :filter_ids, [Integer], required: false, description: 'Ignored, the form updater narrows the records of a field itself', deprecation_reason: 'The form updater narrows the records of a field itself.'
  end
end
